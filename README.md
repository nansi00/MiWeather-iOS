# 米天气 (MiWeather for iOS)

基于 **小米天气服务端聚合源（`wtr-v3`）** + **RainViewer 动态降水雷达** 的原生 SwiftUI iPhone 天气应用，支持 Windows 开发 + GitHub Actions 云端免费编译 `.ipa` + 手机侧载自签安装（兼容 iOS 17 ～ iOS 27+）。

## 功能亮点
- **小米天气聚合数据源（带精准 `locationKey`）**：实时聚合各地气象局实况、彩云天气（风/逐时逐日降水概率/AQI/未来 2 小时 120 分钟降水曲线）、墨迹天气（紫外线）、中国环境监测总站（AQI 与 6 项分项污染物）。
- **未来 2 小时分钟级降水曲线**：使用原生 Swift Charts 绘制 120 分钟降水强度曲线，并显示最近降水带距离提示。
- **动态降水雷达图**：基于原生 MapKit + RainViewer 公开雷达瓦片，支持播放/暂停与时间轴拖动回放。
- **仿小米天气动态背景**：根据当前天气与昼夜自动切换天空渐变与实时粒子动效（晴光、飘云、小雨/暴雨、飘雪、雾霾、星夜）。
- **多城市管理与自动定位**：支持 GPS 定位自动反查区县 `locationKey`，以及关键字实时搜索添加/排序/删除城市。

## 无 Mac 自动打包 `.ipa`（3 步上手）

1. **在 GitHub 新建一个仓库**（公开或私有均可），然后把本目录代码推上去：
   ```powershell
   cd C:\Users\KN\Documents\MiWeather-iOS
   git init
   git add .
   git commit -m "feat: initial MiWeather iOS app"
   git branch -M main
   git remote add origin https://github.com/<你的用户名>/<仓库名>.git
   git push -u origin main
   ```
2. **等待 GitHub Actions 自动编译**（约 2~3 分钟）：
   - 打开 GitHub 仓库的 **Actions** 页面 → 点进最新的 `Build Unsigned IPA` 任务。
   - 构建完成后，在页面底部 **Artifacts** 下载 `MiWeather-unsigned-ipa.zip`，解压得到 `MiWeather-unsigned.ipa`。
   - 如果想直接挂到 Release 下载，执行 `git tag v1.0.0 && git push origin v1.0.0` 即可自动生成 Release。
3. **侧载自签到 iPhone**：
   - 将 `MiWeather-unsigned.ipa` 传到 iPhone，使用 SideStore / AltStore / 巨魔（TrollStore）/ 自签工具签名安装即可。

## 注意事项
- 首次打开会请求“使用 App 期间定位”权限，用于在小米定位接口反查您所在区县的 `locationKey`；若拒绝定位，仍可在左上角 `+` 手动搜索并添加任意城市。
- 最低部署目标设为 `iOS 17.0`，可完美兼容 iOS 27.3 及 GitHub Actions 云端 Xcode 环境。
