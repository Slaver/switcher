import Carbon

/// Secure input is the system-wide flag raised by password fields and other
/// protected surfaces. Text replacement must fail closed while it is active.
public enum SecureInput {
    public static var isActive: Bool {
        IsSecureEventInputEnabled()
    }
}
