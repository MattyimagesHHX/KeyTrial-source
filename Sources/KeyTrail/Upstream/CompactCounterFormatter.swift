// Adapted from debugtheworldbot/keyStats, commit 9bf60b26f0a13a339dffec024c970c93d4c5d203.
// Copyright (c) 2026 pipizhu. MIT; see Resources/KeyStats-LICENSE.txt.
import Foundation

/// Formats menu bar counters with up to three significant digits.
func formatMenuBarCompactNumber(_ number: Int) -> String {
    guard number >= 1_000 else { return "\(number)" }

    let units = ["k", "M", "B", "T", "P", "E"]
    var divisor = 1_000.0
    var unitIndex = 0

    while unitIndex < units.count - 1 && Double(number) / divisor >= 1_000 {
        divisor *= 1_000
        unitIndex += 1
    }

    let value = Double(number) / divisor
    let integerDigits = max(1, Int(log10(value)) + 1)
    let decimalPlaces = max(0, 3 - integerDigits)
    let scale = pow(10.0, Double(decimalPlaces))
    let truncatedValue = floor(value * scale) / scale

    return String(format: "%.\(decimalPlaces)f%@", truncatedValue, units[unitIndex])
}

