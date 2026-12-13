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
| **教学与学业** | 网络学堂（公告、课件、作业、讨论与日历）、教务课表与成绩查询、校历、雨课堂（只读） |
| **生活与财务** | 校园一卡通余额与流水趋势、宿舍电费与缴费记录、宿舍洗衣房空闲状态查询 |
| **空间与资讯** | 图书馆选座与研讨间预约、空教室查询、体育场馆预约、信息门户资讯浏览 |
| **账号与隐私** | 支持统一身份认证与二次验证；账号凭据与离线缓存仅保存在本地设备 |

## 下载与使用

前往 [Releases](https://github.com/canxin121/thudo/releases) 页面下载对应平台的安装包（支持 Android、iOS、macOS、Windows、Linux）。

## 从源码运行

需要本地已安装 Flutter 与 Rust 工具链，并将 `thudo` 与 `thukit` 克隆在同一父目录下：

```bash
git clone https://github.com/canxin121/thudo.git
git clone https://github.com/canxin121/thukit.git

cd thudo
flutter pub get
flutter run
```

## 相关项目

- **[ThuKit](https://github.com/canxin121/thukit)**：THUdo 底层使用的跨平台 Rust 校园服务 SDK 与 Flutter FFI 插件。

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。

> 免责声明：THUdo 为第三方开源项目，与清华大学无官方隶属关系。
