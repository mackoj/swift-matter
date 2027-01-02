"""Has chip-tool encode every command and attribute of some clusters, and keeps what it sends.

It can't send what a device answers. An attribute that can't be written is written all the same: the device refuses it,
but it was encoded. Each is sent twice: with everything, and without what can be absent or null.

    vectors.py <description of the clusters> <folder of the generated clusters> <output> <cluster>…
"""
import concurrent.futures
import json
import os
import queue
import re
import subprocess
import sys
import time

NODE = "1"
SIZES = {"8": 0, "16": 1, "24": 2, "32": 2, "40": 3, "48": 3, "56": 3, "64": 3}
ALIASES = {
    "elapsed_s": "int32u", "epoch_s": "int32u", "epoch_us": "int64u", "node_id": "int64u", "vendor_id": "int16u",
    "endpoint_no": "int16u", "group_id": "int16u", "cluster_id": "int32u", "devtype_id": "int32u",
    "status": "int8u", "fabric_idx": "int8u",
}


def description(path):
    text = re.sub(r"/\*.*?\*/|//[^\n]*", "", open(path).read(), flags=re.S)
    first = re.search(r"^(?:\w+ )*cluster \w+ = ", text, re.M).start()
    clusters = {}
    for match in re.finditer(r"^(?:\w+ )*cluster (\w+) = \d+ \{(.*?)^\}", text, re.S | re.M):
        clusters[match[1]] = Cluster(match[1], text[:first], match[2])
    return clusters


class Cluster:
    def __init__(self, name, shared, body):
        self.name = name
        self.types = {}
        for source in (shared, body):
            for kind, type_name, content in re.findall(r"(enum|bitmap|struct) (\w+)[^{;]*\{(.*?)\}", source, re.S):
                self.types[type_name] = (kind, content)
        self.attributes = [
            (int(number), field_type, attribute + is_list, qualities)
            for qualities, field_type, attribute, is_list, number in re.findall(
                r"((?:\w+ )*?(?:access\([^)]*\) )?(?:\w+ )*?)(\w+(?:<\d+>)?) (\w+)(\[\])? = (\d+);",
                "\n".join(l for l in body.splitlines() if re.search(r"^\s*(\w+ )*attribute ", l)),
            )
            if int(number) < 0xFFF8
        ]
        self.commands = [
            (int(number), command, request)
            for command, request, number in re.findall(r"command (?:access\([^)]*\) )?(\w+)\((\w*)\): \w+ = (\d+);", body)
        ]

    def fields(self, struct):
        return re.findall(r"((?:\w+ )*?)(\w+(?:<\d+>)?) (\w+)(\[\])? = (\d+);", self.types[struct][1])


class Values:
    """A different value for each field, as far as its type allows."""

    def __init__(self, cluster, is_full):
        self.cluster, self.is_full, self.count = cluster, is_full, 0

    def value(self, field_type, is_list=False):
        if is_list:
            return [self.value(field_type) for _ in range(2 if self.is_full else 1)]
        self.count += 1
        name, _, limit = field_type.rstrip(">").partition("<")
        name = ALIASES.get(name, name)
        if name in self.cluster.types:
            kind, content = self.cluster.types[name]
            if kind == "struct":
                return self.structure(name)
            values = [int(value, 0) for value in re.findall(r"= (\w+)(?: \[[^\]]*\])?;", content)]
            return values[self.count % len(values)]
        if name == "boolean":
            return self.count % 2 == 0
        if name in ("single", "double"):
            return self.count + 0.5
        if name.endswith("octet_string"):
            return "hex:" + "".join(f"{(self.count * 16 + i) % 256:02x}" for i in range(min(int(limit or 16), 32)))
        if name.endswith("char_string"):
            return f"text{self.count}"[: int(limit or 99)]
        size, sign = re.fullmatch(r"int(\d+)([us])", name).groups()
        number = [0, 300, 70_000, 5_000_000_000][SIZES[size]] + self.count
        return -number if sign == "s" else number

    def structure(self, name):
        result = {}
        for qualities, field_type, field, is_list, _ in self.cluster.fields(name):
            result.update(self.member(qualities, field_type, field, is_list))
        return result

    def member(self, qualities, field_type, field, is_list):
        # The fabric is for the device to say. chip-tool wants it, and doesn't send it.
        if field == "fabricIndex":
            return {field: 1}
        if not self.is_full and "optional" in qualities.split():
            return {}
        if not self.is_full and "nullable" in qualities.split():
            return {field: None}
        return {field: self.value(field_type, is_list)}


def element(data, start, is_tagged=True):
    """The end of the TLV element at `start`, where its value is, and its tag."""
    control = data[start]
    tag = data[start + 1] if control >> 5 == 1 else None
    position = start + (2 if control >> 5 == 1 else 1)
    kind = control & 0x1F
    if kind < 8:
        return position + (1 << (kind & 3)), position, tag
    if kind in (8, 9, 20):
        return position, position, tag
    if kind in (10, 11):
        return position + (4 if kind == 10 else 8), position, tag
    if kind < 20:
        size = 1 << (kind & 3)
        return position + size + int.from_bytes(data[position : position + size], "little"), position, tag
    first = position
    while data[position] != 0x18:
        position = element(data, position)[0]
    return position + 1, first, tag


def children(data, start):
    _, position, _ = element(data, start)
    while data[position] != 0x18:
        end, _, tag = element(data, position)
        yield tag, position
        position = end


def untagged(data, start):
    end, value, _ = element(data, start)
    return bytes([data[start] & 0x1F]) + data[value:end]


def child(data, start, tag):
    return next((position for found, position in children(data, start) if found == tag), None)


def encoded(payloads, is_command):
    """The value in the messages: the fields of a command, or an attribute, whose list may come one item at a time."""
    items, value = [], None
    for data in payloads:
        for _, entry in children(data, child(data, 0, 2)):
            if is_command:
                fields = child(data, entry, 1)
                return untagged(data, fields) if fields else b"\x15\x18"
            content = child(data, entry, 2)
            path = child(data, entry, 1)
            if child(data, path, 5) is not None:
                items.append(untagged(data, content))
            else:
                value = untagged(data, content)
    if value is not None and value[0] == 0x16:
        return value[:-1] + b"".join(items) + b"\x18"
    return value


def chip_tool(*arguments, state="/tmp"):
    return subprocess.run(
        ["/root/chip-tool", *arguments], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace",
        timeout=60, env={**os.environ, "TMPDIR": state}).stdout


def letters(name):
    return re.sub(r"[^a-z0-9]", "", name.lower())


def names(*arguments):
    return {letters(name): name for name in re.findall(r"\| \* ([\w-]+)", chip_tool(*arguments))}


def options(*arguments):
    return {letters(name): name for name in re.findall(r"\[(--[\w-]+)\]", chip_tool(*arguments))}


def argument(value):
    if isinstance(value, bool):
        return "1" if value else "0"
    return json.dumps(value) if isinstance(value, (dict, list)) or value is None else str(value)


def start_device(number):
    """A device and a folder for chip-tool, which two processes can't share."""
    state = f"/tmp/vectors{number}"
    os.makedirs(state)
    subprocess.Popen(
        ["/root/all-devices-app", "--device", "chime:1", "--KVS", f"{state}/device", "--discriminator", str(3840 + number),
         "--passcode", "20202021", "--secured-device-port", str(5600 + number)],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(3)
    pairing = chip_tool(
        "pairing", "onnetwork-long", NODE, "20202021", str(3840 + number), "--bypass-attestation-verifier", "true",
        state=state)
    if "commissioning completed with success" not in pairing:
        sys.exit("no device to talk to:\n" + pairing[-2000:])
    return state


def send(job, states):
    cluster, name, is_command, arguments, optional = job
    state = states.get()
    try:
        output = chip_tool(
            *arguments, NODE, "1", *optional, "--trace_decode", "1", "--trace_log", "1", state=state)
    finally:
        states.put(state)
    payloads = []
    for line in output.splitlines():
        if "SecMsgSent" in line and "json|" in line:
            message = json.loads(re.sub(r"\x1b\[[0-9;]*m", "", line.split("json|", 1)[1]))
            # The interaction model: a write or a command.
            if message["protocol_id"] == 1 and message["protocol_opcode"] in (6, 8):
                payloads.append(bytes.fromhex(message["payload_hex"]))
    if not payloads:
        reason = re.findall(r"\[TOO\] (.*)", output)
        return f"{cluster.name}.{name}: {' '.join(arguments + optional)}\n" + "\n".join(reason[-4:] or [output[-600:]])
    return encoded(payloads, is_command)


def jobs(cluster):
    tool = letters(cluster.name)
    commands, attributes = names(tool), names(tool, "force-write") | names(tool, "write")
    writable = names(tool, "write")
    for is_full in (True, False):
        for number, command, request in cluster.commands:
            if not request:
                continue
            values, required, optional = Values(cluster, is_full), [], []
            known = options(tool, commands[letters(command)])
            for qualities, field_type, field, is_list, _ in cluster.fields(request):
                for value in values.member(qualities, field_type, field, is_list).values():
                    if "optional" in qualities.split():
                        optional += [known[letters(field)], argument(value)]
                    else:
                        required.append(argument(value))
            yield number, is_full, (cluster, command, True, [tool, commands[letters(command)], *required], optional)
        for number, field_type, attribute, qualities in cluster.attributes:
            values, is_list = Values(cluster, is_full), attribute.endswith("[]")
            attribute = attribute.removesuffix("[]")
            is_null = not is_full and "nullable" in qualities.split()
            value = None if is_null else values.value(field_type, is_list)
            verb = "write" if letters(attribute) in writable else "force-write"
            yield number, is_full, (
                cluster, attribute, False, [tool, verb, attributes[letters(attribute)], argument(value)], [])


def swift_names(folder, cluster):
    """What the library calls them, by their numbers."""
    source = open(f"{folder}/{cluster.name}.swift").read()
    attributes = {
        int(number, 16): f"{cluster.name}.{name.strip('`')}"
        for name, number in re.findall(r"static let (`?\w+`?) = \w*Attribute<.*>\((0x\w+)\)", source)
    }
    commands = {number: f"{cluster.name}.{name}.self" for number, name, request in cluster.commands if request}
    return attributes, commands


def main():
    path, folder, output, *wanted = sys.argv[1:]
    clusters = description(path)
    lines, failures = [], []
    states = queue.Queue()
    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        for state in pool.map(start_device, range(6)):
            states.put(state)
        for name in wanted:
            cluster = clusters[name]
            attributes, commands = swift_names(folder, cluster)
            work = list(jobs(cluster))
            vectors, seen = [], set()
            for (number, _, job), value in zip(work, pool.map(lambda entry: send(entry[2], states), work)):
                if not isinstance(value, bytes):
                    failures.append(value)
                    continue
                swift = (commands if job[2] else attributes)[number]
                if (swift, value) not in seen:
                    seen.add((swift, value))
                    vectors.append((job[2], number, f'        Vector({swift}, "{value.hex()}"),'))
            if vectors:
                variable = name[0].lower() + name[1:]
                lines += ["", f"    static let {variable} = ["]
                lines += [line for _, _, line in sorted(vectors, key=lambda vector: vector[:2])] + ["    ]"]
            print(f"{name}: {len(vectors)}", flush=True)
    all_of_them = ", ".join(re.findall(r"static let (\w+) = \[", "\n".join(lines)))
    with open(output, "w") as file:
        file.write(
            "// Made by chip-tool, with Interop/run.sh vectors. Do not edit.\n\nimport MatterClusters\n\n"
            f"extension Vector {{\n    static let all = [\n        {all_of_them},\n    ].flatMap(\\.self)\n"
            + "\n".join(lines) + "\n}\n")
    print("\n".join(str(failure) for failure in failures))
    sys.exit(1 if failures else 0)


main()
