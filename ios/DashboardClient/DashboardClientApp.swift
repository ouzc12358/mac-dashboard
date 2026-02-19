import SwiftUI
import UIKit

final class DashboardOrientationDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil
    ) -> Bool {
        application.isIdleTimerDisabled = true
        return true
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        .landscape
    }
}

private final class DashboardHostingController<Content: View>: UIHostingController<Content> {
    override var prefersStatusBarHidden: Bool { true }
    override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .none }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
    override var shouldAutorotate: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation { .landscapeRight }
}

private struct DashboardFullscreenRoot<Content: View>: UIViewControllerRepresentable {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    func makeUIViewController(context: Context) -> DashboardHostingController<Content> {
        let vc = DashboardHostingController(rootView: content)
        vc.view.backgroundColor = .black
        vc.view.insetsLayoutMarginsFromSafeArea = false
        vc.modalPresentationCapturesStatusBarAppearance = true
        vc.setNeedsStatusBarAppearanceUpdate()
        return vc
    }

    func updateUIViewController(_ uiViewController: DashboardHostingController<Content>, context: Context) {
        uiViewController.rootView = content
        uiViewController.setNeedsStatusBarAppearanceUpdate()
        uiViewController.setNeedsUpdateOfHomeIndicatorAutoHidden()
    }

    func sizeThatFits(
        _ proposal: ProposedViewSize,
        uiViewController: DashboardHostingController<Content>,
        context: Context
    ) -> CGSize? {
        let screen = UIScreen.main.bounds.size
        let width = proposal.width ?? screen.width
        let height = proposal.height ?? screen.height
        return CGSize(width: width, height: height)
    }
}

@main
struct DashboardClientApp: App {
    @UIApplicationDelegateAdaptor(DashboardOrientationDelegate.self)
    private var orientationDelegate

    var body: some Scene {
        WindowGroup {
            DashboardFullscreenRoot {
                DashboardView()
                    .preferredColorScheme(.dark)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea(.all)
            .task {
                await forceLandscape()
            }
        }
    }

    @MainActor
    private func forceLandscape() async {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else { return }
        print("[LAYOUT] scene.before screen=\(UIScreen.main.bounds) scene=\(scene.screen.bounds) orientation=\(scene.interfaceOrientation.rawValue)")
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscape))
        print("[LAYOUT] scene.requested landscape")
    }
}
