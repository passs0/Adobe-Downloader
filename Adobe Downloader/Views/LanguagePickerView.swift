import SwiftUI

struct LanguagePickerView: View {
    @Environment(\.dismiss) private var dismiss
    let languages: [(code: String, name: String)]
    let onSelect: (String) -> Void

    @State private var searchText: String = ""
    @State private var selectedLanguage: String = ""

    private var filteredLanguages: [(code: String, name: String)] {
        guard !searchText.isEmpty else { return languages }
        let query = searchText.lowercased()
        return languages.filter {
            $0.name.lowercased().contains(query) || $0.code.lowercased().contains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Select Install Language")
                    .font(.headline)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.bar)

            Divider()

            TextField("Search languages…", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

            List(filteredLanguages, id: \.code, selection: $selectedLanguage) { language in
                HStack {
                    Text(language.name)
                    Spacer()
                    Text(language.code)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    if selectedLanguage == language.code {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    selectedLanguage = language.code
                    onSelect(language.code)
                    dismiss()
                }
            }
            .listStyle(.inset)

            Divider()

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
        .frame(width: 340, height: 420)
    }
}
