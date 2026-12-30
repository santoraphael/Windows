import AppKit

/// Only a confirmed configuration is made permanent. The preview is
/// scoped to this process, so a crash cannot leave a trial active.
final class ArrangementPreview: ObservableObject {
    @Published private(set) var pending: DisplayTransaction?
    @Published private(set) var seconds = 15
    @Published var error: String?
    private var timer: Timer?
    private weak var control: PassageController?
    private var deadline = Date.distantPast

    func preview(_ proposed: DisplayArrangement, control: PassageController, moved: [String]) {
        guard pending == nil, let original = DisplayArrangement(control.topology), proposed != original else { return }
        guard let trial = DisplayTransaction(original: original, proposed: proposed) else {
            error = localizedUI("Verifique se todas as telas estão conectadas e sem espelhamento.",
                                "Check that all displays are connected and mirroring is off.")
            return
        }
        error = nil
        self.control = control
        control.beginPreview(proposed, moved: moved)
        guard trial.apply(proposed, permanent: false) else {
            control.endPreview(keep: false)
            error = localizedUI("O macOS recusou a mudança. Saia da tela cheia e tente de novo.",
                                "macOS declined the change. Exit full screen and try again.")
            return
        }
        pending = trial
        seconds = 15
        deadline = Date().addingTimeInterval(15)
        let countdown = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.seconds = max(0, Int(ceil(self.deadline.timeIntervalSinceNow)))
            if self.seconds == 0 { self.revert() }
        }
        timer = countdown
        RunLoop.main.add(countdown, forMode: .common)
    }

    func keep() {
        guard let trial = pending else { return }
        guard trial.matches(trial.proposed), trial.apply(trial.proposed, permanent: true),
              trial.matches(trial.proposed) else {
            error = localizedUI("Não foi possível confirmar a disposição.", "Could not confirm the arrangement.")
            revert()
            return
        }
        finish(keep: true)
    }

    func revert() {
        guard let trial = pending else { return }
        if !trial.matches(trial.original) && !trial.apply(trial.original, permanent: false) {
            error = localizedUI("Confira a disposição em Ajustes de Telas. O macOS não conseguiu restaurar a anterior.",
                                "Check Displays in System Settings. macOS could not restore the previous arrangement.")
        }
        finish(keep: false)
    }

    private func finish(keep: Bool) {
        timer?.invalidate()
        timer = nil
        control?.endPreview(keep: keep)
        pending = nil
    }
}
