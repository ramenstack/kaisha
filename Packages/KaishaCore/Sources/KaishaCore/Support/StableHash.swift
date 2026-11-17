import Foundation

/// Stable 64-bit FNV-1a: identical across launches and machines (unlike `Hasher`), so a project
/// keeps its tie color and a session its hair and suit from one run to the next.
public enum StableHash {
    public static func fnv1a(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01b3
        }
        return hash
    }
}
