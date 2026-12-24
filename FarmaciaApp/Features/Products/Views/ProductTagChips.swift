import SwiftUI
import FarmaciaKit

// MARK: - Product tags
// One mapping from a Product to the board's base name + tag chips, and the chips themselves, shared by the
// Productos row, the quick sheet and the detail.

extension Product {
    var rowTags: ProductRowTags? { ProductRowTags.make(rowTagsInput) }

    var rowTagsInput: ProductRowTags.Input {
        .init(
            baseName: baseName,
            size: size,
            isSterile: isSterile,
            pieces: pieces,
            presentation: presentation,
            name: name,
            generatedName: generatedName,
            medication: medicationDefinition)
    }
}

struct ProductTagChips: View {
    let tags: [String]

    var body: some View {
        FlowLayout(spacing: DS.Space.s1) {
            ForEach(tags, id: \.self) { tag in
                Text(tag)
                    .font(.caption)
                    .foregroundStyle(Color.ds.muted)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Color.ds.line, lineWidth: DS.hairline) }
            }
        }
    }
}
