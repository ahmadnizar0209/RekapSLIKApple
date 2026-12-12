// Processing screen: runs SLIKEngine off the main actor with the progress ring, the three steps and
// Cancel; raises the type-mismatch pop-up; hands the document to the review screen.
import Foundation
import Observation
import SLIKEngine

@MainActor
@Observable
final class ProcessingViewModel {
    @ObservationIgnored unowned let env: AppEnvironment

    private(set) var fileName = ""
    private(set) var fileSize = 0
    private(set) var debtorType: DebtorType = .individu
    private(set) var progress = EngineProgress(step: .readingPDF, page: 0, totalPages: 0)
    @ObservationIgnored private var data: Data?
    @ObservationIgnored private var cancelToken = CancelToken()
    @ObservationIgnored private var task: Task<Void, Never>?

    init(env: AppEnvironment) { self.env = env }

    var fraction: Double { progress.fraction }
    var percentText: String { "\(Int((fraction * 100).rounded()))%" }

    func start(data: Data, fileName: String, type: DebtorType) {
        task?.cancel()
        cancelToken.cancel()
        self.data = data
        self.fileName = fileName
        self.fileSize = data.count
        self.debtorType = type
        progress = EngineProgress(step: .readingPDF, page: 0, totalPages: 0)
        env.router.clearDialogs()
        env.router.screen = .processing
        let token = CancelToken()
        cancelToken = token
        let engine = env.makeEngine()
        PrivacyLog.event("process.start")
        // The view model lives as long as the app environment, so capturing it strongly is safe.
        let onProgress: @Sendable (EngineProgress) -> Void = { p in
            Task { @MainActor in self.apply(p, token: token) }
        }
        task = Task {
            let result: Result<RekapDocument, Error> = await Task.detached(priority: .userInitiated) {
                do {
                    let doc = try await engine.process(pdf: data, fileName: fileName, chosen: type, progress: onProgress, cancel: token)
                    return .success(doc)
                } catch { return .failure(error) }
            }.value
            self.finish(result, engine: engine, token: token)
        }
    }

    private func apply(_ p: EngineProgress, token: CancelToken) {
        guard token === cancelToken, !token.isCancelled else { return }
        if p.step >= progress.step { progress = p }
    }

    private func finish(_ result: Result<RekapDocument, Error>, engine: SLIKEngine, token: CancelToken) {
        guard token === cancelToken else { Task { await engine.close() }; return }
        switch result {
        case .success(let doc):
            data = nil
            env.session.load(doc, engine: engine)
            env.review.reset()
            env.router.screen = .review
            PrivacyLog.event("process.done")
            if doc.identities.count > 1 { env.router.present(.multiIdentity(count: doc.identities.count)) }
        case .failure(let error):
            let e = (error as? EngineError) ?? .notIDeb
            switch e {
            case .typeMismatch(let detected):
                // Keep the bytes so "Ganti ke …" can run again without reopening the file.
                Task { await engine.close() }
                env.router.present(.typeMismatch(detected: detected))
            case .cancelled:
                data = nil
                Task { await engine.close() }
                env.router.screen = .start
            default:
                data = nil
                Task { await engine.close() }
                env.start.show(e, fileName: fileName)
                env.router.screen = .start
            }
        }
    }

    /// "Batal": stops between pages; nothing is counted.
    func cancel() {
        cancelToken.cancel()
        task?.cancel()
        data = nil
        env.router.clearDialogs()
        env.router.screen = .start
        PrivacyLog.event("process.cancel")
    }

    /// Mismatch pop-up: run again with the detected type.
    func switchType(to detected: DebtorType) {
        env.router.dismissDialog()
        guard let data else { env.router.screen = .start; return }
        env.start.debtorType = detected
        start(data: data, fileName: fileName, type: detected)
    }

    /// Mismatch pop-up: back to Start and pick another file.
    func chooseAnotherFile() {
        env.router.dismissDialog()
        data = nil
        env.router.screen = .start
        env.start.chooseAnotherFile()
    }
}
