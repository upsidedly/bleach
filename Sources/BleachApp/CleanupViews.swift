import BleachCore
import SwiftUI

struct SkippedCleanupSummary: View {
    let items: [RecoveryItem]

    var body: some View {
        DisclosureGroup("\(Display.items(items.count)) skipped and unchecked") {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.candidate.path).textSelection(.enabled)
                            if let message = item.message {
                                Text(message).foregroundStyle(.secondary)
                            }
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
            }.frame(height: min(150, CGFloat(items.count) * 55))
        }.font(.caption)
    }
}

struct CleanupView: View {
    @Bindable var model: AppModel
    @State private var showIssues = false

    var body: some View {
        VStack(spacing: 0) {
            if let message = model.statusMessage {
                HStack {
                    Text(message).font(.caption)
                    Spacer()
                    Button { model.statusMessage = nil } label: { Label("Dismiss", systemImage: "xmark").labelStyle(.iconOnly) }.buttonStyle(.plain)
                }.padding(.horizontal, 23).padding(.vertical, 10).background(.quaternary.opacity(0.4))
            }
            if let batch = model.lastBatch, batch.movedCount > 0 {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle").accessibilityHidden(true)
                    Text("\(Display.items(batch.movedCount)) moved to recovery").font(.subheadline.weight(.medium))
                    Spacer()
                    Button("Undo") { model.restore(batch) }.disabled(model.isBusy)
                    Button("View") { model.destination = .recovery }.disabled(model.isBusy)
                }.padding(.horizontal, 23).padding(.vertical, 12).background(.quaternary.opacity(0.4))
            }
            if !model.skippedCleanupItems.isEmpty {
                SkippedCleanupSummary(items: model.skippedCleanupItems)
                    .padding(.horizontal, 23).padding(.vertical, 10).background(.quaternary.opacity(0.4))
            }
            if let plan = model.plan {
                if plan.candidates.isEmpty {
                    EmptyState(symbol: "checkmark.circle", title: plan.origin == "inactive" ? "No inactive dependencies found" : emptyTitle,
                        message: plan.origin == "inactive" ? "Recent projects, live references and environments without a locked reinstall recipe were retained." : emptyMessage) {
                        Button("Scan Again") { model.scan() }.disabled(model.isBusy)
                        moreSpace.disabled(model.isBusy)
                    }
                    issuesButton(plan)
                } else {
                    VStack(alignment: .leading, spacing: 17) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(Display.bytes(model.selectedBytes)).font(.largeTitle.weight(.semibold)).monospacedDigit()
                            VStack(alignment: .leading, spacing: 3) {
                                Text("private selected").font(.subheadline.weight(.medium)).help(StorageUsage.explanation)
                                Text("\(Display.items(model.selectedCandidates.count)) · \(Display.duration(plan.duration))").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        if !model.selectedStorage.details.isEmpty {
                            Text("\(Display.bytes(model.selectedStorage.allocatedBytes)) allocated · \(model.selectedStorage.details)")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2).help(model.selectedStorage.details)
                        }
                        if model.discovery != nil {
                            Text("\(Display.bytes(model.discoveredBytes)) private found with Find More Space · \(Display.items(model.discoveredCandidates.count)) to review")
                                .font(.caption).foregroundStyle(.secondary)
                            if let result = model.discovery, result.installedInstallers > 0 {
                                Text(result.installedInstallers == 1 ? "1 installer matches an app already installed" : "\(result.installedInstallers) installers match apps already installed")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        HStack(spacing: 12) {
                            Picker("Show", selection: $model.filter) {
                                ForEach(CandidateFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 310)
                            Spacer(minLength: 0)
                            Menu {
                                Button("All Categories") { model.category = nil }
                                ForEach(CleanupCategory.allCases.filter { category in plan.candidates.contains { $0.category == category } }) { category in
                                    Button(category.title) { model.category = category }
                                }
                            } label: { Image(systemName: model.category == nil ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill") }
                                .menuStyle(.borderlessButton).frame(width: 22)
                                .accessibilityLabel("Filter category").help(model.category?.title ?? "Filter category")
                        }
                        HStack {
                            Menu {
                                ForEach([CleanupLevel.light, .balanced, .thorough], id: \.self) { level in
                                    Button(level.rawValue) { model.selectLevel(level) }.help(level.detail)
                                }
                            } label: { Label(model.cleanupLevel.rawValue, systemImage: "slider.horizontal.3") }
                                .help(model.cleanupLevel.detail)
                            Toggle("Group by Kind", isOn: $model.groupCleanup).toggleStyle(.button).buttonStyle(.borderless)
                            if !model.selectedPaths.isEmpty { Button("Clear") { model.selectedPaths = []; model.cleanupLevel = .custom }.buttonStyle(.borderless).foregroundStyle(.secondary) }
                            Spacer()
                            moreSpace
                                .buttonStyle(.borderless).disabled(model.isBusy)
                                .help("Discover project artifacts, expanded ZIPs and installers matching apps already installed")
                                .accessibilityIdentifier("find-more-space")
                            issuesButton(plan)
                        }.font(.caption)
                    }.padding(.horizontal, 24).padding(.top, 24).padding(.bottom, 15)
                    Group {
                        if model.groupCleanup { GroupedCleanupList(model: model, candidates: model.visibleCandidates) }
                        else { CandidateTable(model: model, candidates: model.visibleCandidates) }
                    }
                        .overlay {
                            if model.visibleCandidates.isEmpty { ContentUnavailableView.search(text: model.search) }
                        }
                        .searchable(text: $model.search, placement: .toolbar, prompt: "Find an item")
                    SelectionBar(model: model)
                }
            } else {
                EmptyState(symbol: "sparkles", title: "A little more room.",
                    message: "Find old caches, logs, installers and build artifacts. Review each item before choosing how to remove it.") {
                    VStack(spacing: 14) {
                        Button { model.scan() } label: { PrimaryButtonLabel(title: "Scan Your Mac") }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                            .keyboardShortcut(.return, modifiers: [])
                            .disabled(model.isBusy)
                            .accessibilityIdentifier("scan-mac")
                        Text("Scanning changes nothing.").font(.caption).foregroundStyle(.secondary)
                        moreSpace.buttonStyle(.borderless).disabled(model.isBusy)
                    }
                }
            }
        }
    }

    private var emptyTitle: String {
        if model.lastBatch?.items.contains(where: { $0.state == .restored }) == true { return "Cleanup undone" }
        return model.lastBatch == nil ? "No candidates found" : "Nothing else to review"
    }
    private var emptyMessage: String {
        if model.lastBatch?.items.contains(where: { $0.state == .restored }) == true {
            return "Your files are back in their original locations. Scan again to refresh this review."
        }
        return model.lastBatch == nil ? "No eligible files were found in these locations. Find More Space checks project artifacts and expanded ZIP archives." : "Your selected files are in Recovery. Restore them there, or delete the batch to free disk space."
    }

    private var moreSpace: some View {
        Menu("Find More Space") {
            Button("Generated Outputs & Archives") { model.findMoreSpace() }
            Button("Inactive Projects") { model.reviewInactiveProjects() }
        }
    }

    @ViewBuilder private func issuesButton(_ plan: CleanupPlan) -> some View {
        if !plan.issues.isEmpty {
            Button("\(plan.issues.count) skipped") { showIssues = true }
                .buttonStyle(.borderless).foregroundStyle(.secondary)
                .popover(isPresented: $showIssues) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Skipped locations").font(.headline)
                        Text("Unreadable or protected locations do not become cleanup targets.").font(.subheadline).foregroundStyle(.secondary)
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 14) {
                                ForEach(plan.issues) { issue in
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(Display.path(issue.path, home: model.home)).font(.caption.monospaced()).textSelection(.enabled)
                                        Text(issue.message).font(.caption).foregroundStyle(.secondary)
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }.frame(maxHeight: 340)
                    }.padding(20).frame(width: 400)
                }
        }
    }
}

struct CandidateTable: View {
    @Bindable var model: AppModel
    let candidates: [CleanupCandidate]
    var body: some View {
        Table(candidates, selection: $model.focusedCandidate, sortOrder: $model.sortOrder) {
            TableColumn("") { candidate in
                Toggle("Select \(candidate.title)", isOn: Binding(get: { model.activeSelection.contains(candidate.path) },
                                                               set: { model.toggle(candidate, selected: $0) }))
                    .labelsHidden().toggleStyle(.checkbox)
                    .disabled(candidate.recommendation == .blocked || model.isBusy)
                    .help(candidate.blockedReason ?? "Include in cleanup")
            }.width(26)
            TableColumn("Item", value: \.title) { candidate in
                HStack(spacing: 10) {
                    CleanupKindIcon(kind: candidate.kind)
                    VStack(alignment: .leading, spacing: 3) {
                    Text(candidate.title).font(.subheadline.weight(.medium)).lineLimit(1)
                    Text(candidate.kind.title + " · " + candidate.recommendation.label).font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(.vertical, 7)
                    .contextMenu {
                        Button("Reveal in Finder", systemImage: "folder") { model.reveal(candidate.path) }
                        Button("Exclude from Cleanup", systemImage: "hand.raised") { model.protect(candidate.path) }.disabled(model.isBusy)
                    }
            }.width(min: 140, ideal: 240)
            TableColumn("Private", value: \.privateBytes) { candidate in
                Text(Display.bytes(candidate.privateBytes)).monospacedDigit().font(.subheadline)
                    .help("\(Display.bytes(candidate.allocatedBytes)) allocated\(candidate.storage.details.isEmpty ? "" : " · " + candidate.storage.details)")
            }.width(min: 72, ideal: 82, max: 100)
        }
        .tableStyle(.inset(alternatesRowBackgrounds: true))
        .accessibilityIdentifier("cleanup-items")
    }
}

struct CandidateInspector: View {
    @Bindable var model: AppModel
    var body: some View {
        if let candidate = model.inspected {
            ScrollView {
                VStack(alignment: .leading, spacing: 23) {
                    VStack(alignment: .leading, spacing: 12) {
                        CleanupKindIcon(kind: candidate.kind, size: 27)
                        Text(candidate.title).font(.title3.weight(.semibold)).textSelection(.enabled)
                        Text(Display.path(candidate.path, home: model.home)).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled).lineLimit(nil)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        Text(candidate.blockedReason ?? candidate.recommendation.label).font(.subheadline.weight(.semibold))
                        Text(candidate.reason).font(.subheadline).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        Text("What changes").font(.subheadline.weight(.semibold))
                        Text(candidate.consequence).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Grid(alignment: .leading, horizontalSpacing: 15, verticalSpacing: 11) {
                        GridRow { Text("Private").foregroundStyle(.secondary); Text(Display.bytes(candidate.privateBytes)).monospacedDigit().help(StorageUsage.explanation) }
                        GridRow { Text("Allocated").foregroundStyle(.secondary); Text(Display.bytes(candidate.allocatedBytes)).monospacedDigit() }
                        GridRow { Text("Logical").foregroundStyle(.secondary); Text(Display.bytes(candidate.snapshot.logicalBytes)).monospacedDigit() }
                        GridRow { Text("Files").foregroundStyle(.secondary); Text(candidate.snapshot.fileCount.formatted()).monospacedDigit() }
                        GridRow { Text("Changed").foregroundStyle(.secondary); Text(Display.age(candidate.snapshot.newestModification)) }
                    }.font(.caption)
                    if !candidate.storage.details.isEmpty {
                        Text(candidate.storage.details).font(.caption).foregroundStyle(.secondary)
                    }
                    if let proof = candidate.duplicateProof {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Copy kept", systemImage: "checkmark").font(.subheadline.weight(.medium))
                            Text(Display.path(proof.keeperPath, home: model.home)).font(.caption.monospaced()).textSelection(.enabled)
                            DisclosureGroup("Content verification") {
                                Text("Full SHA-256\n\(proof.sha256)").font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled).padding(.top, 5)
                            }.font(.caption)
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Button("Reveal in Finder", systemImage: "folder") { model.reveal(candidate.path) }
                        Button("Exclude from Cleanup", systemImage: "hand.raised") { model.protect(candidate.path) }.disabled(model.isBusy)
                    }.buttonStyle(.borderless).font(.subheadline)
                    Text("Allocation is an estimate. APFS clones, hard links and snapshots can share disk space.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(21).frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(spacing: 11) {
                Image(systemName: "info.circle").font(.title2).foregroundStyle(.tertiary).accessibilityHidden(true)
                Text("Select an item").font(.subheadline.weight(.medium))
                Text("See its location and what removing it changes.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }.padding(30).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct ReviewSheet: View {
    @Bindable var model: AppModel
    let plan: CleanupPlan
    @State private var confirmPermanent = false
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 13) {
                Image(systemName: "clock.arrow.circlepath").font(.system(size: 28, weight: .light)).foregroundStyle(.secondary).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 7) {
                    Text(model.reviewPermanently ? "Delete selected files" : "Review cleanup").font(.title2.weight(.semibold))
                    Text("\(Display.items(plan.candidates.count)) · \(Display.bytes(plan.storage.privateBytes)) private · \(Display.bytes(plan.totalBytes)) allocated").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Text("These files will leave their current locations. Restore them from Recovery, or permanently delete the batch there. Moving files to recovery frees no space; shared blocks can remain after deletion.")
                .font(.body).foregroundStyle(.secondary)
            List(plan.candidates) { candidate in
                HStack(spacing: 10) {
                    CleanupKindIcon(kind: candidate.kind, size: 16)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(candidate.title).font(.subheadline.weight(.medium))
                        Text(Display.path(candidate.path, home: model.home)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer()
                    Text(Display.bytes(candidate.privateBytes)).font(.subheadline).monospacedDigit().help("Private bytes")
                }.padding(.vertical, 5)
            }.listStyle(.inset).frame(minHeight: 140, idealHeight: 240, maxHeight: 320)
            Text("Bleach checks these files again before moving them. If an app recreates a path, restore keeps both copies and asks you to resolve it.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Cancel", role: .cancel) { model.review = nil }.keyboardShortcut(.escape, modifiers: [])
                Spacer()
                Button("Delete Permanently…", role: .destructive) { confirmPermanent = true }
                Button { model.applyReview() } label: { PrimaryButtonLabel(title: "Move to Recovery") }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("confirm-move")
            }
        }.padding(26).frame(width: 520)
            .confirmationDialog("Permanently delete \(Display.items(plan.candidates.count))?", isPresented: $confirmPermanent, titleVisibility: .visible) {
                Button("Delete Permanently", role: .destructive) { model.applyReview(permanently: true) }
                Button("Cancel", role: .cancel) {}
            } message: { Text("This erases only the files listed in this review. It cannot be undone. Existing Recovery batches stay. Shared blocks can remain after deletion.") }
    }
}
