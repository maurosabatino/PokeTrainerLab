import SwiftUI
import Observation
import PokeTrainerLabDomain
import PokeTrainerLabDesignSystem

@Observable @MainActor
final class CatalogAuditViewModel {
    let service: CatalogAuditService
    private(set) var report: CatalogAuditReport?
    private(set) var exportURL: URL?
    private(set) var isWorking = false
    private(set) var progress: Double?
    private(set) var error = false
    private var task: Task<Void, Never>?

    init(service: CatalogAuditService) { self.service = service }

    func start(online: Bool) {
        guard !isWorking else { return }
        isWorking = true
        error = false
        progress = nil
        exportURL = nil
        task = Task {
            defer { isWorking = false; progress = nil; task = nil }
            do {
                let structural = try await service.structural()
                report = structural
                if online {
                    progress = 0
                    report = try await service.online(structural) { [weak self] done, total in
                        await MainActor.run { self?.progress = total == 0 ? 1 : Double(done) / Double(total) }
                    }
                }
                if let report { exportURL = try await service.export(report) }
            } catch is CancellationError {} catch { self.error = true }
        }
    }

    func cancel() { task?.cancel() }
}

struct CatalogAuditView: View {
    @State private var model: CatalogAuditViewModel
    init(service: CatalogAuditService) { _model = State(initialValue: CatalogAuditViewModel(service: service)) }

    var body: some View {
        List {
            Section {
                Button(L10n.Settings.Audit.structural) { model.start(online: false) }
                    .disabled(model.isWorking)
                Button(L10n.Settings.Audit.online) { model.start(online: true) }
                    .disabled(model.isWorking)
                if model.isWorking {
                    if let progress = model.progress { ProgressView(value: progress) }
                    else { Text(L10n.Settings.Audit.loading).font(.caption).ptlShimmer() }
                    Button(L10n.Settings.Audit.cancel) { model.cancel() }
                }
                if model.error { Text(L10n.Settings.Audit.failed) }
            } footer: { Text(L10n.Settings.Audit.explanation) }
            if let report = model.report {
                Section {
                    LabeledContent(L10n.Settings.Audit.sets, value: "\(report.sets.count)")
                    LabeledContent(L10n.Settings.Audit.cards, value: "\(report.assets.filter { $0.kind == "card" }.count)")
                    LabeledContent(L10n.Settings.Audit.emptySets, value: "\(report.sets.filter { $0.printings == 0 }.count)")
                    LabeledContent(L10n.Settings.Audit.incompleteSets, value: "\(report.sets.filter { $0.printings > 0 && $0.printings < $0.expected }.count)")
                    let counts = report.counts
                    ForEach(CatalogArtworkStatus.allCases, id: \.self) { status in
                        LabeledContent(L10n.Settings.Audit.label(status), value: "\(counts[status, default: 0])")
                    }
                }
                if let url = model.exportURL { ShareLink(item: url) { Label(L10n.Settings.Audit.export, systemImage: "square.and.arrow.up") } }
            }
        }
        .navigationTitle(L10n.Settings.Audit.title)
        .onDisappear { model.cancel() }
    }
}
