<div align="center">

<img src="assets/icon/app_icon.png" width="96" height="96" alt="THUdo Logo" />

# THUdo

**面向清华校园日常生活的跨平台客户端**

[![Release](https://img.shields.io/github/v/release/canxin121/thudo?color=660874&label=Release)](https://github.com/canxin121/thudo/releases)
[![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20iOS%20%7C%20macOS%20%7C%20Windows%20%7C%20Linux-660874)](#下载与使用)
[![Engine](https://img.shields.io/badge/Engine-ThuKit-orange?logo=rust&logoColor=white)](https://github.com/canxin121/thukit)
[![License](https://img.shields.io/badge/License-MIT-blue)](LICENSE)

</div>

THUdo 是一款为清华大学师生打造的跨平台校园日常工作台，支持 Android、iOS、macOS、Windows 与 Linux 五端运行，提供简洁统一的界面体验与完整的浅色 / 深色模式切换。界面由 Flutter 构建，底层由独立的 Rust 引擎 [ThuKit](https://github.com/canxin121/thukit) 驱动，兼顾流畅响应与跨平台一致性。

## 主要功能

| 模块 | 功能简介 |
| :--- | :--- |
| **概览与待办** | 首页集中展示今日课程、网络学堂作业与网上服务大厅待办，支持自定义模块排序与显示 |
| **教学与学业** | 网络学堂（公告、课件、作业、讨论与日历）、教务课表/成绩与统一考试安排（多考场自动合并）、培养方案与体测/评教、**学籍与教务 / 论文与毕业**（10 项 ZHJW/BYLX 原生查询及隐私门控按需加载证件照）、校历、雨课堂（只读） |
| **生活与财务** | 校园一卡通余额与流水趋势、宿舍电费与缴费记录、宿舍洗衣房空闲状态、研究生补助/银行缴费/电子发票与**综合财务**（7 项 `BankClient` 严格只读查询与卡号脱敏） |
| **空间与公共服务** | 水木搜索（馆藏与电子文献检索、实时复本/在架查询、全屏缩放馆藏布局图、在线资源 WebView 直达与借阅续借）、图书馆选座与研讨间预约、空教室查询与**教室借用申请**、**历史评教**、体育场馆预约、就业宣讲与**招聘分类浏览**、**校园扩展查询**（校外电子资源、规章制度、教学楼教室、档案去向） |
| **信息门户原生增强** | 6 大原生门户页面：工作台与消息（偏好/语言/常用服务）、活动日程（周视图/附件/按日按月收藏）、校内通知与新闻（AI 翻译/轮播/单位/子分类/最新动态）、应用导航与通讯录（推荐/热门/院系热门/点赞与搜索历史）、师生综合服务大厅（热搜提示/51 部门/公告）、**院系与单位主页** |
| **安全边界与隐私** | 统一身份认证与二次验证（支持持久受信设备与统一脱敏日志诊断）；账号凭据与可配置 TTL 离线缓存仅保存在本地设备；高危与审批流程统一经由免登录 `AuthenticatedWebViewPage` 安全直达 |

## ThuKit SDK 与安全边界

- **全栈原生能力集成**：基于 `thukit` SDK 的 37 个校园服务客户端，覆盖网络学堂、综合教务/毕业离校（ZHJW/BYLX）、水木搜索与实时复本、图书馆选座与研讨间、教室借用、历史评教、综合财务只读查询、就业招聘分类、信息门户原生增强及校园扩展查询。
- **严格 WebView-Only 安全边界**：涉及资金支付、学费/住宿费在线缴费、校园卡写入与充值、统一身份密码修改、访客入校报备、户籍服务、学籍/学位异动以及官方审批提交等 **74 项**注册表目标与高危审批流程，均不在原生层执行高危写操作，统一通过内置免登录 `AuthenticatedWebViewPage` 在官方网页完成。

更多架构、设计规范与运维文档请查阅：
- [全量页面、子页面与排版布局清册](docs/pages-and-subpages-inventory.md)
- [卡片与桌面小组件清册](docs/cards-and-widgets-inventory.md)
- [设计系统与动效加载规范](docs/design-system.md)
- [全平台 Release CI/CD 指南](docs/release-ci.md) · [Apple WidgetKit 配置指南](docs/apple-widgets-setup.md)
- [ThuKit 能力清单与 WebView 安全边界](https://github.com/canxin121/thukit/blob/main/docs/capabilities-and-webview-boundaries.md)

## 下载与使用

前往 [Releases](https://github.com/canxin121/thudo/releases) 页面下载对应平台的安装包（支持 Android、iOS、macOS、Windows、Linux）。

## 从源码运行

需要本地已安装 Flutter 与 Rust 工具链，`flutter pub get` 会自动拉取 `thukit` 依赖：

```bash
git clone https://github.com/canxin121/thudo.git
cd thudo
flutter pub get
flutter run
```

## 相关项目

- **[ThuKit](https://github.com/canxin121/thukit)**：THUdo 底层使用的跨平台 Rust 校园服务 SDK 与 Flutter FFI 插件。

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。

> 免责声明：THUdo 为第三方开源项目，与清华大学无官方隶属关系。
