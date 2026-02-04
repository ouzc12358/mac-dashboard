# Mac mini → iPhone Dashboard (P0)

目标：iPhone 13 作为常驻监控屏（Matrix 主题、3×3 密布局、横屏锁定），Mac mini 作为数据源。

> P0 为了最快跑起来：**HTTP 轮询（1s）** 而不是 WebSocket 推送。
> 后续需要的话再升级成 WebSocket（SwiftNIO）/配对码。

## 结构
- `shared/`：两端共用的数据模型（Codable）
- `mac/DashboardHost/`：macOS 端（菜单栏 App + 本地 HTTP 服务）代码文件
- `ios/DashboardClient/`：iOS 端（SwiftUI + Matrix 背景 + Charts）代码文件

## 你要在 Xcode 里做的事（一次性）

### 1) 创建 macOS 菜单栏 App
1. Xcode → New Project → **App (macOS)**
2. Product Name: `DashboardHost`
3. Interface: SwiftUI, Language: Swift
4. 勾选 **App Sandbox**（默认即可）
5. 把 `dashboard/mac/DashboardHost/*.swift` 拖进项目（Copy items if needed ✅）

运行后，菜单栏会出现 `⎔` 图标。点开可看到服务状态与本机 URL。

### 2) 创建 iOS App
1. Xcode → New Project → **App (iOS)**
2. Product Name: `DashboardClient`
3. Interface: SwiftUI, Language: Swift
4. Deployment Target：按你当前 Xcode 默认（iOS 26.1）
5. 把 `dashboard/ios/DashboardClient/*.swift` 拖进项目（Copy items if needed ✅）

### 3) 共享模型
把 `dashboard/shared/Metrics.swift` 同时拖进两个项目（Copy ✅）。

## 运行方式
- 先跑 macOS 的 `DashboardHost`（会在局域网开放 `http://<mac-ip>:7331/metrics`）
- 再跑 iOS 的 `DashboardClient`：设置里填 `http://<mac-ip>:7331/metrics`，保存后即可看到 1s 刷新曲线。

## 下一步（P1）
- Bonjour 自动发现（免填 IP）
- 磁盘 I/O（读写 B/s）
- 进程列表 Top CPU/Top Mem
- Matrix 主题配置（颜色/雨密度/扫描线）可导出 JSON
