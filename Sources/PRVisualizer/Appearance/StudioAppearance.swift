import SwiftUI

enum StudioScheme: String, CaseIterable {
    case automatic = "System", light = "Light", dark = "Dark"

    var preferred: ColorScheme? {
        switch self {
        case .automatic: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

struct StudioAppearance: DynamicProperty {
    @AppStorage("studio.scheme") var scheme = StudioScheme.automatic
    @AppStorage("studio.material") var material = StudioMaterial.glass
    @AppStorage("studio.accent") var hue = StudioAccent.jade
    @AppStorage("studio.compact") var compact = false
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.accessibilityReduceTransparency) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast

    var theme: StudioTheme {
        let dark = (scheme.preferred ?? systemScheme) == .dark
        return StudioTheme(hue: hue, material: material, dark: dark, compact: compact)
            .resolved(reduceTransparency: reduced, increasedContrast: contrast == .increased)
    }

    var followsAccessibility: Bool { reduced || contrast == .increased }
    var isDefault: Bool { scheme == .automatic && material == .glass && hue == .jade && !compact }

    func reset() {
        scheme = .automatic
        material = .glass
        hue = .jade
        compact = false
    }
}

struct StudioScope: ViewModifier {
    private var appearance = StudioAppearance()

    func body(content: Content) -> some View {
        let theme = appearance.theme
        content.environment(\.studio, theme)
            .tint(theme.accent)
            .preferredColorScheme(appearance.scheme.preferred)
    }
}

struct AppearanceOptions: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("sidebarOnRight") private var onRight = false
    private var appearance = StudioAppearance()

    var body: some View {
        let theme = appearance.theme
        VStack(alignment: .leading, spacing: 19) {
            HStack {
                Text("Appearance").font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }

            Picker("Appearance", selection: appearance.$scheme) {
                ForEach(StudioScheme.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()

            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text("Accent").fontWeight(.semibold)
                    Spacer()
                    Text(verbatim: appearance.hue.rawValue).foregroundStyle(.secondary)
                }
                HStack(spacing: 12) {
                    ForEach(StudioAccent.allCases, id: \.self) { choice in
                        let selected = choice == appearance.hue
                        Button { appearance.hue = choice } label: {
                            Circle()
                                .fill(choice.color(dark: theme.dark))
                                .frame(width: 28, height: 28)
                                .overlay {
                                    if selected {
                                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(theme.onAccent)
                                    }
                                }
                                .padding(3)
                                .overlay(Circle().strokeBorder(selected ? theme.accent : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain).help(choice.rawValue).accessibilityLabel(choice.rawValue)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }

            VStack(alignment: .leading, spacing: 9) {
                Text("Surfaces").fontWeight(.semibold)
                Picker("Surfaces", selection: appearance.$material) {
                    ForEach(StudioMaterial.allCases, id: \.self) { Text(verbatim: $0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).disabled(appearance.followsAccessibility)
                if appearance.followsAccessibility {
                    Text("Your Mac’s accessibility settings keep surfaces solid.").font(.callout).foregroundStyle(.secondary)
                } else if #unavailable(macOS 26) {
                    Text("Glass uses a frosted finish on this version of macOS.").font(.callout).foregroundStyle(.secondary)
                }
            }

            Divider()
            Picker("Sidebar", selection: $onRight) {
                Label("Left", systemImage: "sidebar.left").tag(false)
                Label("Right", systemImage: "sidebar.right").tag(true)
            }.pickerStyle(.segmented)
            Toggle("Compact spacing", isOn: appearance.$compact).toggleStyle(.switch)
            Button("Restore defaults") {
                appearance.reset()
                onRight = false
            }.buttonStyle(.borderless).disabled(appearance.isDefault && !onRight)
        }
        .padding(20).frame(width: 304)
        .background(theme.canvas)
        .tint(theme.accent)
    }
}
