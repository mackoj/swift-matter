public import Matter

/// The Matter SDK's test attestation material, for development and tests.
///
/// It comes from `credentials/` and `DeviceAttestationCredsExample.cpp` in
/// [connectedhomeip](https://github.com/project-chip/connectedhomeip) (Apache License 2.0). The private key is public:
/// it proves nothing, controllers warn about such a device or refuse it, and a product must never ship with it.
///
/// The example declaration is signed by a key of the Connectivity Standards Alliance, whose public certificate is here
/// too.
public enum MatterTestCredentials {
    /// Vendor `0xFFF1`, product `0x8000`.
    public static func deviceAttestation() throws -> DeviceAttestation {
        DeviceAttestation(
            certificate: deviceCertificate, intermediate: intermediateCertificate, declaration: declaration,
            key: try SigningKey(rawRepresentation: deviceKey))
    }

    /// Accepts devices that use the SDK's test material, and no other.
    public static let attestationPolicy = AttestationPolicy(
        trustedAuthorities: [authorityCertificate, authorityWithoutVendorCertificate],
        declarationSigners: [declarationSignerCertificate])

    /// `Chip-Test-DAC-FFF1-8000-0000-Cert.der`
    public static let deviceCertificate = decode(
        """
        MIIB6TCCAY+gAwIBAgIIG9Y4GPFEp5cwCgYIKoZIzj0EAwIwRjEYMBYGA1UEAwwPTWF0dGVyIFRlc3QgUEFJMRQwEgYKKwYBBAGC\
        onwCAQwERkZGMTEUMBIGCisGAQQBgqJ8AgIMBDgwMDAwIBcNMjEwNjI4MTQyMzQzWhgPOTk5OTEyMzEyMzU5NTlaMEsxHTAbBgNV\
        BAMMFE1hdHRlciBUZXN0IERBQyAwMDAwMRQwEgYKKwYBBAGConwCAQwERkZGMTEUMBIGCisGAQQBgqJ8AgIMBDgwMDAwWTATBgcq\
        hkjOPQIBBggqhkjOPQMBBwNCAAT8oTjJK3bhzROHPBnqGXKYSFV4wV230pjRhCX8aEPNUIAo72N0uwvdCTwqDUPG1tLGexArzyBw\
        MdpswOMWT+A1o2AwXjAMBgNVHRMBAf8EAjAAMA4GA1UdDwEB/wQEAwIHgDAdBgNVHQ4EFgQU5XCI9Ejm/5/iAJdEUov57AgvwR8w\
        HwYDVR0jBBgwFoAUr0K3CU3r1RXsbs8zuBEVIl8yUogwCgYIKoZIzj0EAwIDSAAwRQIgBW7jMFwbLoDiJguE1FKOUtrvC4Ab1JLo\
        PveGT8USjEwCIQDph/Qb+Pq+SBBV253a+Kd1VSQsOLXNjr7WcwaNdVKy/Q==
        """)

    /// The scalar of `Chip-Test-DAC-FFF1-8000-0000-Key.der`
    public static let deviceKey = decode(
        """
        IfLj5CDAcBc0gQRptrrRXPMGeCLJpKWWwYb6m+8VP6E=
        """)

    /// `Chip-Test-PAI-FFF1-8000-Cert.der`
    public static let intermediateCertificate = decode(
        """
        MIIB1DCCAXqgAwIBAgIIPmzmUJrYQM0wCgYIKoZIzj0EAwIwMDEYMBYGA1UEAwwPTWF0dGVyIFRlc3QgUEFBMRQwEgYKKwYBBAGC\
        onwCAQwERkZGMTAgFw0yMTA2MjgxNDIzNDNaGA85OTk5MTIzMTIzNTk1OVowRjEYMBYGA1UEAwwPTWF0dGVyIFRlc3QgUEFJMRQw\
        EgYKKwYBBAGConwCAQwERkZGMTEUMBIGCisGAQQBgqJ8AgIMBDgwMDAwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAASA3fEbIo8+\
        MfY7z1eY2hRiOuu96C7zeO6tv7GP4avOMdCO1LIGBLbMxtm1+rZOfeEMt0vgF8nsFRYFbXDyzQsio2YwZDASBgNVHRMBAf8ECDAG\
        AQH/AgEAMA4GA1UdDwEB/wQEAwIBBjAdBgNVHQ4EFgQUr0K3CU3r1RXsbs8zuBEVIl8yUogwHwYDVR0jBBgwFoAUav0idx9RH+y/\
        FkGXZxDc3DGhcX4wCgYIKoZIzj0EAwIDSAAwRQIhAJbJyM8uAYhgBdj1vHLAe3X9mldpWsSRETETi+oDPOUDAiAlVJQ75X1T1sR1\
        99I+v8/CA2zSm6Y5PsfvrYcUq3GCGQ==
        """)

    /// `Chip-Test-PAA-FFF1-Cert.der`
    public static let authorityCertificate = decode(
        """
        MIIBvTCCAWSgAwIBAgIITqjoMYLUHBwwCgYIKoZIzj0EAwIwMDEYMBYGA1UEAwwPTWF0dGVyIFRlc3QgUEFBMRQwEgYKKwYBBAGC\
        onwCAQwERkZGMTAgFw0yMTA2MjgxNDIzNDNaGA85OTk5MTIzMTIzNTk1OVowMDEYMBYGA1UEAwwPTWF0dGVyIFRlc3QgUEFBMRQw\
        EgYKKwYBBAGConwCAQwERkZGMTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABLbLY3KIfyko9brIGqnZOuJDHK2p154kL2UXfvnO\
        2TKijs0Duq9qj8oYShpQNUKWDUU/MD8fGUIddR6Pjxqam3WjZjBkMBIGA1UdEwEB/wQIMAYBAf8CAQEwDgYDVR0PAQH/BAQDAgEG\
        MB0GA1UdDgQWBBRq/SJ3H1Ef7L8WQZdnENzcMaFxfjAfBgNVHSMEGDAWgBRq/SJ3H1Ef7L8WQZdnENzcMaFxfjAKBggqhkjOPQQD\
        AgNHADBEAiBQqoAC9NkyqaAFOPZTaK0P/8jvu8m+t9pWmDXPmqdRDgIgI7rI/g8j51RFtlM5CBpHmUkpxyqvChVI1A0DTVFLJd4=
        """)

    /// `Chip-Test-PAA-NoVID-Cert.der`
    public static let authorityWithoutVendorCertificate = decode(
        """
        MIIBkTCCATegAwIBAgIHC4+6qN2G7jAKBggqhkjOPQQDAjAaMRgwFgYDVQQDDA9NYXR0ZXIgVGVzdCBQQUEwIBcNMjEwNjI4MTQy\
        MzQzWhgPOTk5OTEyMzEyMzU5NTlaMBoxGDAWBgNVBAMMD01hdHRlciBUZXN0IFBBQTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IA\
        BBDvAqgah7aBIfuo0xl4+AejF+UKqKgoRGgokUuTPejt1KXDnJ/3GkzjZH/X9iZTt9JJX8ukwPR/h2iAA54HIEqjZjBkMBIGA1Ud\
        EwEB/wQIMAYBAf8CAQEwDgYDVR0PAQH/BAQDAgEGMB0GA1UdDgQWBBR4XOcFuGuPTm/Hk6pgy0PqaWiC1TAfBgNVHSMEGDAWgBR4\
        XOcFuGuPTm/Hk6pgy0PqaWiC1TAKBggqhkjOPQQDAgNIADBFAiEAue/bPqBqUuwL8B5h2u0sLRVt22zwFBAdq3mPrAX6R+UCIGAG\
        HT411g2dSw1Eja12EvfoXFguP8MS3Bh5TdNzcV5d
        """)

    /// `CSA_Matter_CD_Signing_Key_001.cert.der`
    public static let declarationSignerCertificate = decode(
        """
        MIICBzCCAa2gAwIBAgIHY3NhY2RrMTAKBggqhkjOPQQDAjBSMQwwCgYDVQQKDANDU0ExLDAqBgNVBAMMI01hdHRlciBDZXJ0aWZp\
        Y2F0aW9uIGFuZCBUZXN0aW5nIENBMRQwEgYKKwYBBAGConwCAQwEQzVBMDAgFw0yMjEwMDMxOTI4NTVaGA8yMDcyMDkyMDE5Mjg1\
        NVowWDEMMAoGA1UECgwDQ1NBMTIwMAYDVQQDDClDZXJ0aWZpY2F0aW9uIERlY2xhcmF0aW9uIFNpZ25pbmcgS2V5IDAwMTEUMBIG\
        CisGAQQBgqJ8AgEMBEM1QTAwWTATBgcqhkjOPQIBBggqhkjOPQMBBwNCAATN7uk+RPi3K+PRqcB+IZaLmv/ztAPwXhZp17Hlyu5v\
        x3FLQufiNpXpLNdjVHOigK5ojze7lInhFim5uU/3sJkpo2YwZDASBgNVHRMBAf8ECDAGAQH/AgEAMA4GA1UdDwEB/wQEAwIBhjAd\
        BgNVHQ4EFgQU/jQ/lZlHdjth7kU5ExM4SU/mfY4wHwYDVR0jBBgwFoAUl+Rp0MUEFMJvxwH3fpR3OQmN9qUwCgYIKoZIzj0EAwID\
        SAAwRQIgEDWOcdKsVGtUh3evHbBd1lq4aS7yQtOp6GrOQ3/zXBsCIQDxorh2RXSaI8m2RCcoWaiWa0nLzQepNm3C2jrQVJmC2Q==
        """)

    /// The declaration for vendor `0xFFF1`, products `0x8000` to `0x8063`
    public static let declaration = decode(
        """
        MIICFwYJKoZIhvcNAQcCoIICCDCCAgQCAQMxDTALBglghkgBZQMEAgEwggFwBgkqhkiG9w0BBwGgggFhBIIBXRUkAAElAfH/NgIF\
        AIAFAYAFAoAFA4AFBIAFBYAFBoAFB4AFCIAFCYAFCoAFC4AFDIAFDYAFDoAFD4AFEIAFEYAFEoAFE4AFFIAFFYAFFoAFF4AFGIAF\
        GYAFGoAFG4AFHIAFHYAFHoAFH4AFIIAFIYAFIoAFI4AFJIAFJYAFJoAFJ4AFKIAFKYAFKoAFK4AFLIAFLYAFLoAFL4AFMIAFMYAF\
        MoAFM4AFNIAFNYAFNoAFN4AFOIAFOYAFOoAFO4AFPIAFPYAFPoAFP4AFQIAFQYAFQoAFQ4AFRIAFRYAFRoAFR4AFSIAFSYAFSoAF\
        S4AFTIAFTYAFToAFT4AFUIAFUYAFUoAFU4AFVIAFVYAFVoAFV4AFWIAFWYAFWoAFW4AFXIAFXYAFXoAFX4AFYIAFYYAFYoAFY4AY\
        JAMWLAQTQ1NBMDAwMDBTV0MwMDAwMC0wMCQFACQGACQHASQIABgxfDB6AgEDgBT+ND+VmUd2O2HuRTkTEzhJT+Z9jjALBglghkgB\
        ZQMEAgEwCgYIKoZIzj0EAwIERjBEAiBKEvjUL5AjXAWncSHL664V1ZAUZVjpybR6Gjj3o2p9xQIgIKR0KJfDCu2gpWs24U67yFu9\
        t0ST+ZNYHrBETtbKlAs=
        """)

    private static func decode(_ base64: String) -> [UInt8] {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)
        var bytes: [UInt8] = []
        var buffer = 0
        var bits = 0
        for character in base64.utf8 {
            guard let value = alphabet.firstIndex(of: character) else { continue }
            buffer = buffer << 6 | value
            bits += 6
            if bits >= 8 {
                bits -= 8
                bytes.append(UInt8(buffer >> bits & 0xff))
            }
        }
        return bytes
    }
}
