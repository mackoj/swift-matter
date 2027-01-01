# Glossary

The terms of the Matter specification, as this package uses them.

- **Node**: anything that speaks Matter, controller or device.
- **Device**: a node that offers functions. _Avoid_: accessory, server.
- **Controller**: a node that uses devices. _Avoid_: client, hub.
- **Commissioning**: adding a device to a fabric, from its setup code. _Avoid_: pairing.
- **Fabric**: nodes that trust the same root certificate. A device can belong to several.
- **Fabric authority**: who holds a fabric's root key and signs its nodes' certificates.
- **Endpoint**: one function of a device. Endpoint 0 describes the device itself.
- **Cluster**: a set of attributes and commands with a meaning, such as On/Off.
- **Attribute**: a value of a cluster. **Command**: an action of a cluster.
  **Event**: something that happened in a cluster, which the device remembers for a while.
- **Interaction**: a read, a write, an invoke or a subscription.
- **Session**: an encrypted channel between two nodes, opened with a passcode (PASE) or certificates (CASE).
- **Resumption**: opening a CASE session from the secret of the last one, instead of certificates.
- **Exchange**: a request and its answers within a session.
- **Fail-safe**: the timer that undoes an unfinished commissioning.
- **Attestation**: how a device proves that it is a genuine product.
- **Group**: endpoints that one message commands together. Nothing answers it.
- **Key set**: the keys that the members of some groups share. Key set 0 is the fabric's own.
- **Setup code**: the QR code or the digits that hold a device's passcode and discriminator.
