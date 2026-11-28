import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Keep audio playing when the app is backgrounded or the screen is locked.
    // Session activation is left to the player when playback starts.
    try? AVAudioSession.sharedInstance().setCategory(
      .playback,
      mode: .moviePlayback,
      options: [.allowAirPlay, .allowBluetoothA2DP]
    )

    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
