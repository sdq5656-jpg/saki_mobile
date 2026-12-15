# SAKI Mobile

面向 iOS（兼容 iOS 27.2.1）与 Android 的科幻未来风暗黑记事本应用。

## 核心特性
- **严格科幻 OS 视觉规范**：统一近黑外层背景 `#05080D`、对象填充 `#0A121C`、未来式 45° 切角天蓝微荧光线框 `#00E5FF`、纯白用户输入文字 `#FFFFFF`，除输入框外所有交互对象点击均有统一高亮反馈。
- **原图 Logo 与零延迟启动特效**：严格使用未修改的 `skynet.png` 作为应用图标与启动页六边形标志，下方呈现天蓝微荧光文字 `我、忘却を恐れるなかれ`，本地数据库就绪后立即进入主界面，无任何人为延时。
- **记事本核心能力**：
  - 事项列表仅展示标题与闹钟状态图标，支持拖动排序与左滑确认删除。
  - 每个事项支持最多 **63 张**本地相册图片（自动生成缩略图流畅预览）与最多 **63 段**长按麦克风录音（跨平台标准 AAC `.m4a`）。
  - 每个事项支持独立本地通知闹钟（开关、时间选择、单次 / 每日提醒）。
  - 支持 `.saki` 跨操作系统无损导入导出（iOS 与 Android 互通）。
- **升级零数据丢失**：所有数据库与附件存于系统持久化目录（`Application Support`），固定 Bundle ID `com.saki.mobile`，新版本覆盖安装或自签续签均完整保留数据。

---

## 一键云编译并安装到 iPhone（Sideloadly）

由于当前开发机为 Windows，本仓库已内置 GitHub Actions 云编译工作流，免费自动生成 iOS `.ipa` 与 Android `.apk`：

### 第 1 步：推送代码到 GitHub
1. 在 GitHub 创建一个新仓库（可设为 **Private 私有仓库**，免费额度支持 GitHub Actions）。
2. 在 `e:\工作区\app\saki_mobile` 目录执行：
   ```powershell
   git init
   git add .
   git commit -m "Initial SAKI Mobile v1.0"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/<仓库名>.git
   git push -u origin main
   ```

### 第 2 步：下载云端编译好的安装包
1. 打开 GitHub 仓库的 **Actions** 页面，等待 `Build SAKI Mobile (iOS IPA & Android APK)` 运行完成（约 3~5 分钟）。
2. 在页面底部的 **Artifacts** 区域下载：
   - **`SAKI_Mobile_iOS_unsigned`**（解压得到 `SAKI_Mobile_iOS_unsigned.ipa`）
   - **`SAKI_Mobile_Android`**（解压得到 `SAKI_Mobile_Android.apk`，随时可用于安卓手机）

### 第 3 步：使用 Sideloadly 自签安装到 iPhone
1. 在 Windows 上安装并打开 **Sideloadly**，用数据线连接 iPhone。
2. 将 `SAKI_Mobile_iOS_unsigned.ipa` 拖入 Sideloadly，填入您的个人 Apple ID，点击 **Start** 完成签名安装。
3. 首次打开前，在 iPhone 的 **设置 → 通用 → VPN 与设备管理** 中信任您的个人开发者证书，即可正常启动 **SAKI Mobile**。
4. **后续升级 / 7 天续签**：只要保持同一个 Apple ID 与本项目的固定 Bundle ID（`com.saki.mobile`），直接用 Sideloadly 覆盖安装新版本 `.ipa`，所有记事本条目、图片、录音与闹钟数据均完整保留。
