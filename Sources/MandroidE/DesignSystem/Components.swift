import SwiftUI

enum StatusTone {
    case neutral, success, warning, error
    var color: Color {
        switch self {
        case .neutral: .secondary
        case .success: AppTheme.accent
        case .warning: AppTheme.warning
        case .error: AppTheme.error
        }
    }
}

struct StatusBadge: View {
    let title: String
    var symbol = "circle.fill"
    var tone: StatusTone = .neutral
    var body: some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(tone.color)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(tone.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
            .accessibilityElement(children: .combine)
    }
}

struct InlineNotice: View {
    let message: String
    var symbol = "info.circle"
    var body: some View {
        Label { Text(message).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: symbol) }
            .font(.callout).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppTheme.Space.md)
            .background(AppTheme.accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
            .accessibilityElement(children: .combine)
    }
}

struct SectionHeading: View {
    let title: String
    var subtitle: String?
    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Space.xs) {
            Text(title).font(AppTheme.TypeStyle.section).accessibilityAddTraits(.isHeader)
            if let subtitle { Text(subtitle).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

struct OperationProgressView: View {
    let title: String
    var fraction: Double?
    var cancel: (() -> Void)?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if fraction == nil { ProgressView().controlSize(.small) }
                Text(title).font(.callout).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if let cancel { Button("Cancel", action: cancel).controlSize(.small) }
            }
            if let fraction { ProgressView(value: fraction).accessibilityLabel(title) }
        }.padding(AppTheme.Space.md)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(AppTheme.separator, lineWidth: 0.5))
    }
}

struct ShortcutCard: View {
    let title: String
    let subtitle: String
    let symbol: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol).font(.title3).foregroundStyle(AppTheme.accent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.body.weight(.medium))
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(AppTheme.separator, lineWidth: 0.5))
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain)
    }
}

struct SheetHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.title2.weight(.semibold))
            Text(subtitle).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
