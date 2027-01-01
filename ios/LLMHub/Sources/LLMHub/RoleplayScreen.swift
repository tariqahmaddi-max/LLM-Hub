import SwiftUI

enum RoleplayMediaKind: String, Hashable {
    case image
    case video
    case sound
}

private struct RoleplayModelOption: Identifiable {
    let id: String
    let name: String
}

struct RoleplaySetup: Hashable {
    let roles: String
    let setting: String
    let scenario: String
    let mainPrompt: String
    let textModelName: String
    let imageModelID: String?
    let videoModelID: String?
    let soundModelName: String?
    let enablesImages: Bool
    let enablesVideos: Bool
    let enablesSound: Bool

    var systemPrompt: String {
        """
        \(mainPrompt.trimmingCharacters(in: .whitespacesAndNewlines))

        ROLES:
        \(roles.trimmingCharacters(in: .whitespacesAndNewlines))

        SETTING:
        \(setting.trimmingCharacters(in: .whitespacesAndNewlines))

        ACTIVE SCENARIO:
        \(scenario.trimmingCharacters(in: .whitespacesAndNewlines))

        Stay in character, maintain continuity, and do not write dialogue or actions for the user's role.
        """
    }
}

@MainActor
struct RoleplayScreen: View {
    @EnvironmentObject private var settings: AppSettings
    let onNavigateBack: () -> Void
    let onNavigateToModels: () -> Void
    let onStartRoleplay: (RoleplaySetup) -> Void

    @State private var roles = ""
    @State private var setting = ""
    @State private var scenario = ""
    @State private var mainPrompt = ""
    @State private var scenarios: [String] = []
    @State private var textModels: [AIModel] = []
    @State private var imageModels: [AIModel] = []
    @State private var videoModels: [AIModel] = []
    @State private var soundModels: [AIModel] = []
    @State private var selectedTextModel = ""
    @State private var selectedImageModel = ""
    @State private var selectedVideoModel = ""
    @State private var selectedSoundModel = ""
    @State private var enablesImages = false
    @State private var enablesVideos = false
    @State private var enablesSound = false
    @State private var isGenerating = false
    @State private var errorMessage: String?

    private var selectedModel: AIModel? {
        textModels.first { $0.name == selectedTextModel }
    }

    private var canStart: Bool {
        selectedModel != nil
            && !roles.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !scenario.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !mainPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            ApolloLiquidBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Button(action: onNavigateBack) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .buttonStyle(.plain)
                        Text(settings.localized("feature_roleplay"))
                            .font(.title2.bold())
                            .foregroundColor(.white)
                        Spacer()
                    }

                    Text(settings.localized("feature_roleplay_desc"))
                        .font(.subheadline)
                        .foregroundColor(.white.opacity(0.7))

                    section(settings.localized("roleplay_roles")) {
                            TextEditor(text: $roles)
                                .frame(minHeight: 88)
                                .scrollContentBackground(.hidden)
                                .foregroundColor(.white)
                                .accessibilityLabel(settings.localized("roleplay_roles"))
                    }

                    section(settings.localized("roleplay_setting")) {
                        TextEditor(text: $setting)
                            .frame(minHeight: 72)
                            .scrollContentBackground(.hidden)
                            .foregroundColor(.white)
                            .accessibilityLabel(settings.localized("roleplay_setting"))
                    }

                    section(settings.localized("roleplay_ai_model")) {
                        if textModels.isEmpty {
                            Button(action: onNavigateToModels) {
                                Label(settings.localized("download_a_model"), systemImage: "arrow.down.circle")
                            }
                            .buttonStyle(ApolloIconButtonStyle())
                        } else {
                            Picker(settings.localized("roleplay_ai_model"), selection: $selectedTextModel) {
                                ForEach(textModels) { model in
                                    Text(model.name).tag(model.name)
                                }
                            }
                            .tint(.white)
                        }
                    }

                    section(settings.localized("roleplay_scenarios")) {
                        HStack {
                            Button {
                                generateScenarios()
                            } label: {
                                Label(settings.localized("roleplay_generate_scenarios"), systemImage: "text.badge.plus")
                            }
                            .buttonStyle(ApolloIconButtonStyle())
                            .disabled(isGenerating || selectedModel == nil || roles.isEmpty || setting.isEmpty)
                            if isGenerating { ProgressView().tint(.white) }
                        }
                        TextEditor(text: $scenario)
                            .frame(minHeight: 76)
                            .scrollContentBackground(.hidden)
                            .foregroundColor(.white)
                            .accessibilityLabel(settings.localized("roleplay_scenarios"))
                        ForEach(Array(scenarios.enumerated()), id: \.offset) { entry in
                            Button {
                                scenario = entry.element
                            } label: {
                                Text(entry.element)
                                    .font(.subheadline)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    section(settings.localized("roleplay_main_prompt")) {
                        Button {
                            generateMainPrompt()
                        } label: {
                            Label(settings.localized("roleplay_generate_prompt"), systemImage: "text.badge.plus")
                        }
                        .buttonStyle(ApolloIconButtonStyle())
                        .disabled(isGenerating || selectedModel == nil || roles.isEmpty || scenario.isEmpty)
                        TextEditor(text: $mainPrompt)
                            .frame(minHeight: 120)
                            .scrollContentBackground(.hidden)
                            .foregroundColor(.white)
                            .accessibilityLabel(settings.localized("roleplay_main_prompt"))
                    }

                    mediaSection(
                        title: settings.localized("feature_image_generator"),
                        models: imageModels.map { RoleplayModelOption(id: $0.id, name: $0.name) },
                        selection: $selectedImageModel,
                        enabled: $enablesImages
                    )
                    mediaSection(
                        title: settings.localized("feature_video_generator"),
                        models: videoModels.map { RoleplayModelOption(id: $0.id, name: $0.name) },
                        selection: $selectedVideoModel,
                        enabled: $enablesVideos
                    )
                    mediaSection(
                        title: settings.localized("feature_music_generator"),
                        models: soundModels.map { RoleplayModelOption(id: $0.name, name: $0.name) },
                        selection: $selectedSoundModel,
                        enabled: $enablesSound
                    )

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundColor(ApolloPalette.destructive)
                    }

                    Button {
                        guard let model = selectedModel else { return }
                        onStartRoleplay(RoleplaySetup(
                            roles: roles,
                            setting: setting,
                            scenario: scenario,
                            mainPrompt: mainPrompt,
                            textModelName: model.name,
                            imageModelID: enablesImages ? selectedImageModel : nil,
                            videoModelID: enablesVideos ? selectedVideoModel : nil,
                            soundModelName: enablesSound ? selectedSoundModel : nil,
                            enablesImages: enablesImages,
                            enablesVideos: enablesVideos,
                            enablesSound: enablesSound
                        ))
                    } label: {
                        Text(settings.localized("roleplay_start"))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(ApolloIconButtonStyle())
                    .disabled(!canStart || isGenerating)
                }
                .padding(20)
            }
        }
        .task { refreshModels() }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.bold())
                .foregroundColor(.white)
            content()
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private func mediaSection(
        title: String,
        models: [RoleplayModelOption],
        selection: Binding<String>,
        enabled: Binding<Bool>
    ) -> some View {
        section(title) {
            Toggle(title, isOn: enabled)
                .tint(ApolloPalette.accentStrong)
                .disabled(models.isEmpty)
            if !models.isEmpty {
                Picker(title, selection: selection) {
                    ForEach(models) { model in
                        Text(model.name).tag(model.id)
                    }
                }
                .tint(.white)
            }
        }
    }

    private func refreshModels() {
        let downloads = ModelDownloadViewModel.shared
        let installed = DownloadedModelCatalog.downloaded()
        let mediaModels = ModelData.allModels().filter { downloads.isDownloaded($0) }
        textModels = installed.filter(\.isLanguageModel)
        imageModels = mediaModels.filter(\.isDrawThingsImageGeneration)
        videoModels = mediaModels.filter(\.isDrawThingsVideoGeneration)
        soundModels = mediaModels.filter { $0.category == .musicGeneration }
        if selectedTextModel.isEmpty { selectedTextModel = textModels.first?.name ?? "" }
        if selectedImageModel.isEmpty { selectedImageModel = imageModels.first?.id ?? "" }
        if selectedVideoModel.isEmpty { selectedVideoModel = videoModels.first?.id ?? "" }
        if selectedSoundModel.isEmpty { selectedSoundModel = soundModels.first?.name ?? "" }
    }

    private func generateScenarios() {
        runLocalGeneration(
            request: """
            Create exactly 10 distinct, concise roleplay scenario ideas from the setting and roles below.
            Return one idea per line, numbered 1 through 10. Do not add an introduction or conclusion.
            ROLES:
            \(roles)
            SETTING:
            \(setting)
            """,
            maxTokens: 1200
        ) { result in
            let ideas = result.components(separatedBy: .newlines).compactMap { line -> String? in
                let clean = line.replacingOccurrences(
                    of: #"^\s*(?:\d+[.)-]\s*|[-*]\s*)"#,
                    with: "",
                    options: .regularExpression
                ).trimmingCharacters(in: .whitespacesAndNewlines)
                return clean.isEmpty ? nil : clean
            }
            guard ideas.count >= 10 else {
                errorMessage = settings.localized("error")
                return
            }
            scenarios = Array(ideas.prefix(10))
            scenario = scenarios[0]
            errorMessage = nil
        }
    }

    private func generateMainPrompt() {
        runLocalGeneration(
            request: """
            Write a concise system prompt for an immersive roleplay using the characters, setting, and chosen scenario.
            Keep the player in control of their own character. Do not write dialogue for the player's role.
            Return only the prompt text.
            ROLES:
            \(roles)
            SETTING:
            \(setting)
            SCENARIO:
            \(scenario)
            """,
            maxTokens: 1200
        ) { result in
            mainPrompt = result.trimmingCharacters(in: .whitespacesAndNewlines)
            errorMessage = nil
        }
    }

    private func runLocalGeneration(request: String, maxTokens: Int, completion: @escaping (String) -> Void) {
        guard let model = selectedModel else { return }
        isGenerating = true
        errorMessage = nil
        Task {
            let backend = LLMBackend.shared
            backend.contextWindow = Double(min(4096, backend.modelMaxContextWindow(for: model)))
            backend.maxTokens = maxTokens
            var output = ""
            do {
                try await backend.loadModel(model)
                try await backend.generate(
                    prompt: request,
                    systemPrompt: "Follow the requested output format exactly.",
                    maxTokensOverride: maxTokens
                ) { content, _, _ in
                    output = content
                }
                isGenerating = false
                completion(output)
            } catch {
                isGenerating = false
                errorMessage = error.localizedDescription
            }
        }
    }
}
