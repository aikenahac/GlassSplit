import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = SplitterViewModel()

    var body: some View {
        ZStack {
            background

            VStack {
                GlassEffectContainer(spacing: 16) {
                    headerStrip

                    HStack(alignment: .top, spacing: 16) {
                        sourceCard
                        settingsCard
                    }

                    exportCard
                }
                .padding(20)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(minWidth: 960, minHeight: 620)
        .animation(.spring(response: 0.42, dampingFraction: 0.9), value: viewModel.isWorking)
        .animation(.spring(response: 0.42, dampingFraction: 0.9), value: viewModel.lastResult?.parts.count ?? 0)
        .onChange(of: viewModel.maxPartSizeMB) {
            viewModel.clampPartSize()
        }
    }

    private var headerStrip: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("GlassSplit")
                    .font(.system(size: 30, weight: .bold, design: .rounded))

                Text("Split oversized audio and video into standalone clips with the format you want.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 12)

            HStack(spacing: 10) {
                InfoPill(title: "Style", value: "Liquid glass")
                InfoPill(title: "Target", value: "Approx. sizes")
                InfoPill(title: "Export", value: "Playable clips")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        }
    }

    private var sourceCard: some View {
        GlassCard(
            title: "Source",
            subtitle: "Choose the file to split.",
            symbol: "waveform.and.movie"
        ) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.selectedFileName)
                        .font(.headline)
                        .lineLimit(2)

                    Text(viewModel.selectedFileSizeText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 10) {
                    InfoPill(title: "Kind", value: viewModel.sourceMediaKind.summaryLabel)

                    if viewModel.selectedFileURL != nil {
                        InfoPill(title: "Output", value: viewModel.selectedOutputFormat.label)
                    }
                }

                Text("Clips stay close to your target size. The last clip may be smaller.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)

                HStack(spacing: 10) {
                    Button("Choose File", action: viewModel.chooseFile)
                        .buttonStyle(.glassProminent)

                    if viewModel.selectedFileURL != nil {
                        Button("Replace", action: viewModel.chooseFile)
                            .buttonStyle(.glass)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var settingsCard: some View {
        GlassCard(
            title: "Export",
            subtitle: "Size, format, and destination.",
            symbol: "slider.horizontal.3"
        ) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Max part size")
                            .font(.subheadline.weight(.semibold))

                        Text("About \(viewModel.partSizeText) per clip")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 10)

                    HStack(spacing: 10) {
                        TextField(
                            "10",
                            value: $viewModel.maxPartSizeMB,
                            format: .number.precision(.fractionLength(0...1))
                        )
                        .font(.headline)
                        .textFieldStyle(.plain)
                        .frame(width: 84)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 12)
                        .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        Text("MB")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)

                        Stepper("", value: $viewModel.maxPartSizeMB, in: 1...50_000, step: 1)
                            .labelsHidden()
                    }
                }

                Divider()

                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Output format")
                            .font(.subheadline.weight(.semibold))

                        Text(viewModel.outputFormatSummaryText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    Spacer(minLength: 10)

                    Picker("Output format", selection: $viewModel.selectedOutputFormat) {
                        ForEach(viewModel.availableOutputFormats) { format in
                            Text(format.label).tag(format)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .frame(width: 140)
                    .disabled(viewModel.selectedFileURL == nil)
                }

                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Output folder")
                            .font(.subheadline.weight(.semibold))

                        Spacer(minLength: 10)

                        HStack(spacing: 10) {
                            Button("Choose Folder", action: viewModel.chooseOutputDirectory)
                                .buttonStyle(.glass)

                            if viewModel.outputRootDirectory != nil {
                                Button("Use Source Folder", action: viewModel.resetOutputDirectory)
                                    .buttonStyle(.glass)
                            }
                        }
                    }

                    Text(viewModel.outputSummaryText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var exportCard: some View {
        GlassCard(
            title: "Run",
            subtitle: "Split when the plan looks right.",
            symbol: "sparkles.rectangle.stack"
        ) {
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(viewModel.splitPlanText)
                        .font(.headline)

                    Text(viewModel.statusMessage)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)

                    if viewModel.isWorking {
                        HStack(spacing: 10) {
                            ProgressView()
                                .controlSize(.regular)

                            Text("Writing clips to disk...")
                                .font(.subheadline.weight(.medium))
                        }
                    }

                    if let errorMessage = viewModel.errorMessage {
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(.red)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 12)
                            .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    HStack(spacing: 10) {
                        Button("Split File", action: viewModel.split)
                            .buttonStyle(.glassProminent)
                            .disabled(!viewModel.canSplit)

                        if viewModel.lastResult != nil {
                            Button("Reveal Output", action: viewModel.revealOutput)
                                .buttonStyle(.glass)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Divider()

                resultsPane
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private var resultsPane: some View {
        if let result = viewModel.lastResult {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    InfoPill(title: "Parts", value: "\(result.parts.count)")
                    InfoPill(title: "Format", value: result.outputFormat.label)
                    InfoPill(title: "Total", value: result.totalBytes.fileSizeString)
                }

                Text(result.outputDirectory.path(percentEncoded: false))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .textSelection(.enabled)

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(result.parts.prefix(3))) { part in
                        HStack(spacing: 10) {
                            Text(part.url.lastPathComponent)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)

                            Spacer(minLength: 10)

                            Text(part.size.fileSizeString)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 8)
                        .padding(.horizontal, 12)
                        .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if result.parts.count > 3 {
                        Text("+\(result.parts.count - 3) more clips in the output folder")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 10) {
                    Button("Reveal Manifest", action: viewModel.revealManifest)
                        .buttonStyle(.glass)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text("Results")
                    .font(.headline)

                Text("Your output summary appears here after the split. We only preview a few clips so the window stays compact.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)

                HStack(spacing: 10) {
                    InfoPill(title: "Format", value: viewModel.selectedOutputFormat.label)
                    InfoPill(title: "Folder", value: "Ready")
                }
            }
        }
    }

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.11, blue: 0.17),
                    Color(red: 0.07, green: 0.15, blue: 0.23),
                    Color(red: 0.03, green: 0.06, blue: 0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(Color.cyan.opacity(0.28))
                .frame(width: 320, height: 320)
                .blur(radius: 110)
                .offset(x: -250, y: -220)

            Circle()
                .fill(Color.blue.opacity(0.26))
                .frame(width: 380, height: 380)
                .blur(radius: 140)
                .offset(x: 280, y: -160)

            Circle()
                .fill(Color.white.opacity(0.06))
                .frame(width: 400, height: 400)
                .blur(radius: 160)
                .offset(x: 120, y: 260)
        }
        .ignoresSafeArea()
    }
}

private struct GlassCard<Content: View>: View {
    let title: String
    let subtitle: String
    let symbol: String
    let content: Content

    init(
        title: String,
        subtitle: String,
        symbol: String,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.title3.weight(.bold))

                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        }
    }
}

private struct InfoPill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(value)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(.white.opacity(0.14), in: Capsule(style: .continuous))
    }
}
