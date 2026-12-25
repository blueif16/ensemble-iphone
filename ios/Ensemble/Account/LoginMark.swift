import SwiftUI

/// A login's own mark, as the service's page for signing in has it (cloud/src/sign-in.ts, `MARKS`), 20 points. Apple's stands in the system's button
/// (`LoginButton`).
struct LoginMark: View {
    let login: Login

    var body: some View {
        Group {
            switch login {
            case .apple: EmptyView()
            case .google: ZStack { ForEach(Self.google.indices, id: \.self) { i in Drawn(path: Self.google[i].0, box: CGRect(x: 0, y: 0, width: 48, height: 48)).fill(Self.google[i].1) } }
            case .github: Drawn(path: Self.github, box: CGRect(x: 1.3125, y: 1.28125, width: 13.375, height: 13.0312))
            }
        }
        .frame(width: 20, height: 20)
        .accessibilityHidden(true)
    }

    private static let google: [(Path, Color)] = [
        ("M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z", Color(light: 0xEA4335, dark: 0xEA4335)),
        ("M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z", Color(light: 0x4285F4, dark: 0x4285F4)),
        ("M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z", Color(light: 0xFBBC05, dark: 0xFBBC05)),
        ("M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z", Color(light: 0x34A853, dark: 0x34A853)),
    ].map { (Path(svg: $0.0), $0.1) }
    private static let github = Path(svg: "M8 1.3a6.665 6.665 0 0 1 5.413 10.56 6.677 6.677 0 0 1-3.288 2.432c-.333.067-.458-.142-.458-.316 0-.226.008-.942.008-1.834 0-.625-.208-1.025-.45-1.233 1.483-.167 3.042-.734 3.042-3.292a2.58 2.58 0 0 0-.684-1.792c.067-.166.3-.85-.066-1.766 0 0-.559-.184-1.834.683a6.186 6.186 0 0 0-1.666-.225c-.567 0-1.134.075-1.667.225-1.275-.858-1.833-.683-1.833-.683-.367.916-.134 1.6-.067 1.766a2.594 2.594 0 0 0-.683 1.792c0 2.55 1.55 3.125 3.033 3.292-.192.166-.367.458-.425.891-.383.175-1.342.459-1.942-.55-.125-.2-.5-.691-1.025-.683-.558.008-.225.317.009.442.283.158.608.75.683.941.133.376.567 1.092 2.242.784 0 .558.008 1.083.008 1.242 0 .174-.125.374-.458.316a6.662 6.662 0 0 1-4.559-6.325A6.665 6.665 0 0 1 8 1.3Z")
}
