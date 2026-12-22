import SwiftUI

/// What a closed step needs, as one quiet line: "făină · cacao · praf de copt".
struct StepNeedsLine: View {
    let draft: RecipeDraft
    let step: RecipeDraft.Step

    var body: some View {
        let names: [String] = draft.ingredientLines(of: step).map { RecipeText.shortIngredient($0) }
        if !names.isEmpty {
            Text(names.joined(separator: " · "))
                .font(.system(.footnote))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The open step's ingredients as labels: tap one to take it out, + to tick others.
struct StepLabels: View {
    let draft: RecipeDraft
    let step: RecipeDraft.Step
    let number: Int
    @State private var picking = false

    var body: some View {
        let mine: [String] = draft.ingredientLines(of: step)
        if !draft.pickableIngredients.isEmpty {
            FlowLayout(spacing: 8) {
                ForEach(Array(mine.enumerated()), id: \.offset) { item in label(item.element) }
                addButton(showsWord: mine.isEmpty)
            }
            .sheet(isPresented: $picking) { StepIngredientPicker(draft: draft, stepID: step.id, number: number) }
        }
    }

    private func label(_ line: String) -> some View {
        let name = RecipeText.shortIngredient(line)
        return Button {
            Haptics.select()
            withAnimation(.snappy(duration: 0.2)) { draft.toggleIngredient(line, step: step.id) }
        } label: {
            HStack(spacing: 8) {
                Text(name).font(.system(.subheadline, weight: .medium)).foregroundStyle(Theme.text)
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.muted)
            }
            .padding(.leading, 16).padding(.trailing, 12)
            .frame(minHeight: 44)
            .background(Capsule().fill(Theme.surface2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Scoate \(name) de la pasul \(number)")
    }

    private func addButton(showsWord: Bool) -> some View {
        Button { picking = true } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus").font(.system(size: 16, weight: .semibold))
                if showsWord { Text("Ingrediente").font(.system(.subheadline, weight: .semibold)) }
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 13)
            .frame(minWidth: 44, minHeight: 44)
            .background(Capsule().strokeBorder(Theme.accent, lineWidth: 1.2))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Alege ingredientele pasului \(number)")
    }
}

/// The recipe's ingredients to tick for one step.
private struct StepIngredientPicker: View {
    let draft: RecipeDraft
    let stepID: UUID
    let number: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Pasul \(number)").font(.ktTitle2).foregroundStyle(Theme.text)
                Spacer()
                Button("Gata") { dismiss() }
                    .font(.ktButton)
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.plain)
                    .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(draft.pickableIngredients.enumerated()), id: \.offset) { item in row(item.element) }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 20)
            }
        }
        .background(Theme.background)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var picked: [String] {
        guard let step = draft.steps.first(where: { $0.id == stepID }) else { return [] }
        return draft.ingredientLines(of: step)
    }

    private func row(_ line: String) -> some View {
        let on = picked.contains(line)
        return Button {
            Haptics.select()
            draft.toggleIngredient(line, step: stepID)
        } label: {
            HStack(spacing: 12) {
                Text(line).font(.ktBody).foregroundStyle(Theme.text).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if on { Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.accent) }
            }
            .padding(.vertical, 8)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.border).frame(height: 0.5) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
