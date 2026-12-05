import Dependencies
import SwiftUI

#if DEBUG
    // UI テストでは API サーバー・OS のパスキー UI・キーチェーンをフェイクに差し替える
    if let scenario = UITestScenario.fromEnvironment() {
        prepareDependencies { scenario.prepare(&$0) }
    }
#endif

PasskeyApp.main()
