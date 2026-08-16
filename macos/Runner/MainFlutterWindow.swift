import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // 透明圆角窗口：
    // 1. 窗口背景透明（Flutter 内容层之外的区域透出桌面）
    self.backgroundColor = .clear
    self.isOpaque = false
    // 2. Flutter 内容层不透明标记关闭，透明像素真正透出
    flutterViewController.view.wantsLayer = true
    flutterViewController.view.layer?.isOpaque = false
    // 3. 内容层按窗口圆角裁剪，窗口轮廓完全由圆角决定，
    //    不再受 macOS 系统默认小圆角遮罩影响。
    //    注意：窗口圆角只在这里定义（32px），Flutter 侧不再重复裁剪。
    flutterViewController.view.layer?.cornerRadius = 32
    flutterViewController.view.layer?.masksToBounds = true

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
