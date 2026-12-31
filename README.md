# ShuYo for HarmonyOS

> **课程编号**：`1SS1090002` ｜ **课程名称**：多模态大模型理论与实践

简体中文 | [English](README_EN.md)

[![Upstream](https://img.shields.io/badge/upstream-shuosc%2FShuYo-1668DC)](https://github.com/shuosc/ShuYo)
[![Version](https://img.shields.io/badge/version-1.1.0%2B29-0D9488)](AppScope/app.json5)
[![HarmonyOS](https://img.shields.io/badge/HarmonyOS-ArkTS%20%2F%20ArkUI-0A59F7)](build-profile.json5.example)
[![License](https://img.shields.io/badge/license-Custom%20(No%20Claude%20Agent)-red)](LICENSE)

专为上海大学（SHUer）打造的 **HarmonyOS 原生（ArkTS / ArkUI）** 一站式校园服务应用，依据上海大学开源社区项目 [shuosc/ShuYo](https://github.com/shuosc/ShuYo) 的接口规范与功能设计实现，并结合鸿蒙系统能力深度适配手机、平板与 2in1 设备。

> **声明**：
> - 本项目为非官方第三方开源客户端，版本号与业务 HTTP 请求头当前对齐上游 `ShuYo v1.1.0+29`。
> - **请求头与平台标识说明**：
>   - 全局 HTTP `User-Agent` 运行时通过 `@kit.ArkWeb` 的 `webview.WebviewController.getDefaultUserAgent()` 动态获取当前设备真实的系统默认 UA，获取异常时回退至上游 `ClientUserAgent.ios`。
>   - 仅系统公告接口（`GET /api/v1/announcements`）因上游定向枚举仅支持 `android` / `ios` 二选一而显式标记 `platform=ios`；其余 `api.shuyo.work` 业务接口（更新检查、心跳、意见反馈、课评纠错与设备会话）均使用真实鸿蒙标识（`platform: openharmony`、`deviceLabel: HarmonyDevice`）。
> - 所有校园账号凭据、SSO Cookie 与 eportal 令牌仅保存在本机 HarmonyOS 应用沙箱中，直连上海大学官方认证服务，不经过第三方中转服务器。

---

## 核心功能

- **统一身份认证与校外访问**：支持上海大学统一身份认证（账号密码本机 RSA-1024 加密 / 短信与企微二次验证 / 企业微信扫码登录），支持直连优先与校内 WebVPN 自动回退。
- **课表与日程**：本科生 / 研究生多学期课表同步、自定义课程、云端课表分享码与好友课表对比、标准 `.ics` 日程导出、教学周手动校准。
- **鸿蒙原生体验**：
  - 桌面服务卡片（今日课表 / 周课表卡片与自定义背景样式）
  - 课程实况窗（Live View）与系统代理提醒（课前提醒、图书馆签到提醒、关注公告提醒）
  - HDS 沉浸式光感材质与自适应多端布局（Phone / Tablet / 2in1）
- **学业进度与成绩排名**：培养方案修读树、计划内外课程与资格证书查询、历年成绩与学院/专业排名统计。
- **空教室查询**：支持宝山、延长、嘉定三校区按教学楼、日期、节次筛选空闲教室，支持直连与 WebVPN 自动切换。
- **图书馆座位预约**：同时接入 There 预约系统（校本部图书馆、24H 学习空间、延长智能中心、科学与艺术中心）与超星系统（钱伟长图书馆、嘉定联合馆、延长文荟馆），支持选座、签到、取消与退座。
- **校园卡与动态口令**：校园卡余额与状态查询、最长 365 天消费流水（90 天自动分片拉取）、统一身份动态口令（OTP）一键获取。
- **通知公告与官方校历**：聚合上海大学及各学院 40 个官方公告源（支持 ETag 304 协商缓存与 SHA-256 校验）、本科生院今年与往年校历归档浏览。
- **课程评价与离线校园地图**：对接 ShuYo 课评系统（搜索、榜单、学院课程、课表匹配、学生实名评课与纠错）；内置宝山/延长/嘉定三校区离线矢量地图与地点检索。

---

## 编译与运行

### 环境要求

- **DevEco Studio**（配套 **HarmonyOS SDK `26.0.0`** / `modelVersion: 26.0.0`）
- 命令行工具 `ohpm`、`hvigorw`（DevEco Studio 自带）

### 1. 将 `build-profile.json5.example` 改名为 `build-profile.json5`（必需）

出于签名安全考虑，根目录 `build-profile.json5` 已被 `.gitignore` 忽略，仓库内仅提交脱敏模板 [build-profile.json5.example](build-profile.json5.example)。**缺少根目录 `build-profile.json5` 将无法同步工程或编译。**

拉取代码后，请先在项目根目录将 `build-profile.json5.example` **复制或重命名**为 `build-profile.json5`：

```powershell
# Windows (PowerShell) — 复制改名（推荐，不污染模板文件）
Copy-Item build-profile.json5.example build-profile.json5

# 或直接重命名
Rename-Item build-profile.json5.example build-profile.json5
```

```bash
# macOS / Linux — 复制改名
cp build-profile.json5.example build-profile.json5

# 或直接重命名
mv build-profile.json5.example build-profile.json5
```

> 如需真机运行或安装调试包，请在 DevEco Studio 中打开 `File -> Project Structure -> Project -> Signing Configs`，勾选 **Automatically generate signature** 自动生成本地调试签名（该改动仅写入已被忽略的 `build-profile.json5`，不会提交到 Git）。

### 2. 安装依赖与编译

**方式一：DevEco Studio（推荐）**
1. 直接使用 DevEco Studio 打开项目根目录。
2. 等待 Sync 与 `ohpm` 依赖同步完成。
3. 配置自动签名后点击 **Run** 即可部署到真机或模拟器。

**方式二：命令行构建 Debug HAP**
```powershell
# 安装依赖
ohpm install

# 构建 Debug HAP（Windows 示例，路径按本机 DevEco Studio 安装位置调整）
& "C:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin\hvigorw.bat" assembleHap --mode module -p product=default -p buildMode=debug --no-daemon
```

构建产物位于 `entry/build/default/outputs/default/`。

---

## 目录结构

```text
.
├── AppScope/                       # 应用级配置与图标资源（app.json5）
├── build-profile.json5.example     # 根目录构建配置模板（脱敏）
├── entry/
│   └── src/main/
│       ├── cpp/                    # Native NAPI 模块（libentry.so）
│       ├── ets/
│       │   ├── common/             # 主题、材质管理、窗口状态、农历与教学周工具
│       │   ├── components/         # 通用卡片、课表视图、校园天空横幅、设置区块等组件
│       │   ├── data/               # 状态 Store、持久化与演示数据
│       │   ├── entryability/       # 主 Ability
│       │   ├── entryformability/   # 桌面服务卡片 Ability
│       │   ├── model/              # 业务数据模型
│       │   ├── pages/              # 各主标签页与二级导航页面
│       │   ├── services/           # 教务、认证、WebVPN、图书馆、课评、公告、实况窗等服务层
│       │   ├── sheets/             # 底部弹窗面板
│       │   └── widget/             # 桌面服务卡片 UI 与模型
│       └── resources/
│           ├── base/               # 中文文案、配色与页面路由配置
│           ├── en_US/              # 英文资源
│           └── rawfile/            # 离线矢量校园地图、图书馆规则与贡献者数据
├── hvigor/                         # Hvigor 构建配置
└── oh-package.json5                # 项目依赖声明
```

---

## 隐私与安全说明

- `.gitignore` 已默认忽略根目录 `build-profile.json5`、`material/` 及 `*.p12` / `*.cer` / `*.csr` / `*.p7b` 等所有本地签名文件，避免误提交个人证书与密码。
- 校园账号密码仅在设备本地完成 RSA-1024 加密并直连 `newsso.shu.edu.cn`；SSO Cookie、WebVPN Token 与 eportal 访问令牌均仅存储于本机应用沙箱。
- 仅在用户主动使用课评写入、云端课表分享或意见反馈时，才通过脱敏后的学校会话凭证与 `api.shuyo.work` 交换学生身份会话。

---

## 致谢、贡献者与许可证

- **共同贡献者（Co-Contributors）**：[Dabing-0x19d](https://github.com/Dabing-0x19d) & [Gemini](https://github.com/gemini-code-assist)
- **致谢**：
  - 业务接口规范与设计理念参考上海大学开源社区项目 [shuosc/ShuYo](https://github.com/shuosc/ShuYo)。
  - 离线矢量校园地图与地点数据源自上海大学交通社 [northleftt/SHUMap](https://github.com/northleftt/SHUMap)。
- **许可证**：详见根目录 [LICENSE](LICENSE)。本仓库采用源码可用自定义许可（*ShuYo for HarmonyOS Source-Available License*），**明确禁止 Claude 及任何基于 Claude 驱动的智能体（Claude / Claude Code / Claude Desktop / Claude API / Anthropic AI Agent）读取、解析、修改、训练或使用本仓库代码**（参见 [CLAUDE.md](CLAUDE.md)）。
