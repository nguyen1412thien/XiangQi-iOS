import SwiftUI

struct ReplayControls: View {
    @Environment(GameViewModel.self) private var vm

    var onAction: () -> Void = {}

    private var position: Int { vm.replayIndex ?? vm.history.count }

    var body: some View {
        GlassEffectContainer(spacing: 3) {
            HStack(spacing: 5) {
                control("Về đầu ván", icon: "backward.end.fill", disabled: position == 0) {
                    vm.jumpToReplay(0, singleStep: false)
                }
                control("Nước trước", icon: "chevron.left", disabled: position == 0) {
                    vm.jumpToReplay(position - 1)
                }
                control(
                    vm.isAutoReplaying ? "Tạm dừng" : "Phát lại",
                    icon: vm.isAutoReplaying ? "pause.fill" : "play.fill",
                    disabled: vm.history.isEmpty
                ) {
                    vm.toggleAutoReplay()
                }
                control("Nước sau", icon: "chevron.right", disabled: position >= vm.history.count) {
                    vm.jumpToReplay(position + 1)
                }
                control("Về hiện tại", icon: "forward.end.fill", disabled: vm.replayIndex == nil) {
                    vm.jumpToReplay(nil, singleStep: false)
                }
            }
        }
    }

    private func control(
        _ title: String, icon: String, disabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
            onAction()
        } label: {
            Label(title, systemImage: icon)
                .labelStyle(.iconOnly)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .xiangqiGlass(Circle(), interactive: !disabled)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
    }
}
