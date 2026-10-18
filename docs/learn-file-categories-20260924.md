# 网络学堂课程资料分类（2026-09-24）

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

对照本地 `../thu_reference/thu-learn-lib/src/index.ts` 的 `getFileCategoryList`、`getFileList`，以及 `src/urls.ts` 的学生/教师固定路由，Shuimuli 在已有的课程资料平铺列表之外加入独立分类读取。分类接口按当前课程角色访问 `/b/wlxt/kj/wlkc_kjflb/{student|teacher}/pageList`，课程 ID 和已证明的 Learn CSRF 由 Rust 附加；请求仍经过当前 Runtime 的 `CampusHttpTransport`。Flutter 不请求接口，也不接收原始分类 ID。

Rust 在请求前要求同账号 Identity/Learn 服务证明、同一 Cookie jar、真实课程列表中的课程 ID 与服务绑定的 CSRF；重定向、登录页、失败封装、异常集合、重复分类和未证明完整性的页数均明确失败。原始 `kjflid` 与课程 ID 一起生成不透明分类选择器，资料列表中对应的选择器也由 Rust 生成；App 仅用这些选择器筛选已读取资料。分类读取按需触发，分类接口失败会单独显示错误及重试，不影响已经成功读取的资料列表。

新增 6 条定向 Rust fixture 覆盖学生/教师固定路由、共享 CSRF、登录页和外服务 CSRF 拒绝、响应字段与去重、课程/账号绑定、CLI 依赖及不完整页数，均通过。Flutter 资料页定向测试覆盖分类筛选和分类失败仍保留资料列表，`flutter analyze --no-pub` 对修改文件通过。桥接由 `flutter_rust_bridge_codegen generate` 生成，未手改生成文件。Rust 回归入口现归 TsinghuaKit 管理，见 [后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

当时的离线计划仅选择统一认证、WebVPN、Learn 会话、课程列表和新增分类项。历史真实只读报告 `.local/backend-check/run-20260923T232243Z-a857859f87074d57bc00f29a2a79a7de/report.json` 记录 5 项 `passed/verified`，退出码 0；分类本身 1 次 HTTP，首门真实课程返回 1 个分类。构建摘要为 `481d12328b88f0837203ad2bc7b730eaa346f1c418ab7a907d6c7af5f9311059`。该结果只证明首门课程的分类读取，不证明所有课程或已登录 App 页面的实际点击；进程退出后该轮内存会话不可恢复。
