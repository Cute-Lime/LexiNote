import SwiftUI

// MARK: - 顏色（冷色調，深淺色模式各一組）
extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

enum Palette {
    static let primary = Color(light: 0x2E7D9A, dark: 0x5BB5D0)        // 主色：青藍
    static let mint = Color(light: 0x4FA99A, dark: 0x7FD1BE)           // 輔色：薄荷（已熟悉、完成）
    static let amber = Color(light: 0xD9962B, dark: 0xF0B955)          // 點綴：只用在連續天數與收藏
    static let danger = Color(light: 0xD9594C, dark: 0xF07A6E)

    static let background = Color(light: 0xF4F7FA, dark: 0x0F1419)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1A2129)
    static let surfaceMuted = Color(light: 0xE9EFF4, dark: 0x232D37)
    static let hairline = Color(light: 0xDCE5EC, dark: 0x2A3540)

    static let textPrimary = Color(light: 0x1B2733, dark: 0xE8EEF3)
    static let textSecondary = Color(light: 0x5B6B7A, dark: 0x93A4B3)
}

// MARK: - 字體
enum AppFont {
    /// 單字本身用襯線體，像字典的詞條
    static func headword(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }

    /// 數字用圓體
    static func number(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .rounded)
    }
}

/// LexiNote 品牌圖樣，供登入與首次使用流程共用。
struct LexiNoteMark: View {
    var size: CGFloat = 82

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.27)
                .fill(Palette.surface)
                .overlay {
                    RoundedRectangle(cornerRadius: size * 0.27)
                        .stroke(Palette.hairline, lineWidth: 1)
                }

            VStack(spacing: size * 0.1) {
                Text("Aa")
                    .font(.system(size: size * 0.42, weight: .semibold, design: .serif))
                    .tracking(-size * 0.03)
                    .foregroundStyle(Palette.textPrimary)

                VStack(alignment: .leading, spacing: size * 0.055) {
                    Capsule()
                        .fill(Palette.mint)
                        .frame(width: size * 0.55, height: size * 0.055)
                    Capsule()
                        .fill(Palette.primary.opacity(0.35))
                        .frame(width: size * 0.38, height: size * 0.055)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("LexiNote")
    }
}

// MARK: - 共用外觀
extension View {
    /// 整個畫面的背景
    func appBackground() -> some View {
        background(Palette.background.ignoresSafeArea())
    }

    /// 白色卡片：淡淡的邊線，不加陰影
    func card(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Palette.hairline, lineWidth: 1)
            }
            .modifier(HoverCardModifier())
    }
}

private struct HoverCardModifier: ViewModifier {
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Palette.primary.opacity(isHovered ? 0.035 : 0))
                    .allowsHitTesting(false)
            }
            .scaleEffect(isHovered ? 1.003 : 1)
            .animation(.easeOut(duration: 0.18), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

// MARK: - 語言
enum AppLanguage {
    /// 目前介面是不是中文
    static var isChinese: Bool {
        Bundle.main.preferredLocalizations.first?.hasPrefix("zh") ?? true
    }
}
