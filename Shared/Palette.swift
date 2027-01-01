import SwiftUI

extension Color {
    /// Daylight through closed eyes. The sleep block, the main button and the alarm screen.
    static let eyelid = Color(red: 1, green: 0.616, blue: 0.690)
    /// Text on eyelid pink.
    static let ink = Color(red: 0.165, green: 0.043, blue: 0.078)

    #if os(watchOS)
        static let cell = Color(red: 0.137, green: 0.110, blue: 0.122)
        static let quietButton = Color(red: 0.180, green: 0.149, blue: 0.161)
        static let label = Color(red: 0.725, green: 0.686, blue: 0.698)
    #else
        /// Buttons and icons: wine in light mode, pink in dark mode.
        static let accent = adaptive(light: (0.604, 0.129, 0.282), dark: (1, 0.616, 0.690))
        static let onAccent = adaptive(light: (1, 1, 1), dark: (0.165, 0.043, 0.078))

        fileprivate typealias RGB = (red: Double, green: Double, blue: Double)
        fileprivate static func adaptive(light: RGB, dark: RGB) -> Color {
            Color(
                uiColor: UIColor { traits in
                    let color = traits.userInterfaceStyle == .dark ? dark : light
                    return UIColor(red: color.red, green: color.green, blue: color.blue, alpha: 1)
                })
        }
    #endif
}

/// The colors of one break bar.
struct BreakBarColors {
    var awake, asleep, spare, latest: Color

    #if os(watchOS)
        static let normal = BreakBarColors(
            awake: Color(red: 0.541, green: 0.353, blue: 0.400), asleep: .eyelid,
            spare: Color(red: 0.294, green: 0.251, blue: 0.263), latest: .white
        )
        /// For the dimmed screen when the wrist is down.
        static let dimmed = BreakBarColors(
            awake: Color(red: 0.306, green: 0.212, blue: 0.239), asleep: Color(red: 0.357, green: 0.200, blue: 0.243),
            spare: Color(red: 0.169, green: 0.137, blue: 0.149), latest: Color(red: 0.604, green: 0.565, blue: 0.576)
        )
    #else
        static let normal = BreakBarColors(
            awake: .adaptive(light: (0.725, 0.471, 0.541), dark: (0.604, 0.392, 0.447)),
            asleep: .adaptive(light: (0.859, 0.333, 0.467), dark: (1, 0.616, 0.690)),
            spare: .adaptive(light: (0.914, 0.875, 0.886), dark: (0.263, 0.220, 0.235)),
            latest: .adaptive(light: (0.165, 0.043, 0.078), dark: (0.980, 0.949, 0.957))
        )
    #endif
}
