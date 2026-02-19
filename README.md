# MatrixDash (Mac mini -> iPhone Dashboard)

把 Mac mini 的实时状态显示到 iPhone 横屏全屏仪表盘，支持 `Classic` / `Matrix Stream` 双模式。

## v0.01 当前能力
- macOS 端 `DashboardHost`（菜单栏应用）提供局域网指标服务：`GET /metrics`（默认端口 `7331`）
- iOS 端 `DashboardClient` 自动通过 Bonjour 发现主机（`_matrixdash._tcp`），也支持手动 endpoint
- iPhone 端强制横屏、全屏显示（隐藏状态栏），并处理刘海安全区
- UI 模式：
  - `Classic`：多卡片指标面板
  - `Matrix Stream`：电影风全屏数据流（无面板）
- 指标数据包含：
  - CPU：总占用、Load(1/5/15)、每核心占用、物理/逻辑核心数
  - 内存：used/total、swap、active/inactive/wired/compressed
  - 网络：rx/tx Bps、接口名、主 IP
  - 磁盘：总量/已用/剩余
  - 系统：thermal pressure、host info（型号、系统版本、uptime）
  - 进程：Top CPU/内存进程

## 项目结构
- `shared/`：共享数据模型（`DashboardEnvelope`）
- `mac/DashboardHost/`：macOS 数据采集与 HTTP 服务
- `ios/DashboardClient/`：iOS 客户端 UI 与轮询逻辑
- `MatrixDash.xcodeproj`：统一工程（无需再手动新建项目）

## 快速开始

### 方式 A：使用 Release 安装包
1. 打开 release 页面：<https://github.com/ouzc12358/mac-dashboard/releases/tag/v0.01>
2. 下载并安装：
   - `DashboardHost-v0.01-unsigned.pkg`（macOS）
   - `DashboardClient-v0.01-debug-iphoneos.ipa`（iOS）
3. 启动 Mac 端后，菜单栏会显示服务状态。

注意：
- `pkg` 目前是 unsigned（未 notarize），首次打开可能需要在系统安全设置中允许。
- `ipa` 为 debug-iphoneos 包，安装能力取决于包内签名和 provisioning 设备范围。

### 方式 B：Xcode 直接运行（推荐开发/调试）
1. 打开 `MatrixDash.xcodeproj`
2. 运行 `DashboardHost`（目标：My Mac）
3. 运行 `DashboardClient`（目标：iPhone 真机）
4. 确保 iPhone 和 Mac 在同一局域网

## 使用说明
1. 首次打开 iOS 客户端会自动发现 Mac；若失败可在 Settings 手动填写：
   - `http://<mac-ip>:7331/metrics`
2. 在 Settings -> `Render` 切换模式：
   - `Classic`
   - `Matrix Stream`
3. `Matrix Stream` 下可三击或长按打开设置。

## 接口说明
- Endpoint: `GET /metrics`
- 示例：

```bash
curl http://<mac-ip>:7331/metrics
```

返回 JSON 主体见 `shared/Metrics.swift` 中 `DashboardEnvelope` 定义。

## 说明
- 当前数据传输是 HTTP 轮询（默认 1s）。
- 目标是稳定、低依赖运行，不引入第三方网络框架。
