# 网络学堂课程资料只读列表：协议与验收边界

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

对照 `../thu_reference/thu-learn-lib/src/urls.ts` 和 `src/index.ts` 的 `getFileList`，网络学堂学生资料列表为固定 `student/kjxxbByWlkcidAndSizeForStudent` 路径，教师列表为固定 `teacher/queryByWlkcid` 路径；均带当前课程 `wlkcid`、`size=200` 和 Learn 会话绑定的 `_csrf`。参考库对学生版接受 `object` 数组，对教师版接受 `object.resultsList` 数组，并读取 `kjxxid`、`wjid`、`bt`、`ms`、`fileSize`、`scsj` 和 `wjlx`。参考实现也提供下载、预览与分类接口，但此次没有为这些接口建立独立的目标和内容证明。

Rust 的 `learn_files.rs` 使用已有 Learn 客户端和同一 `CampusHttpTransport`，只请求这两个固定路径之一，不跟随重定向到别的页面。它要求 Learn CSRF、明确的成功包和数组；登录页、业务失败、异常字段、重复文件与错误路由均返回错误。公开 DTO 只有哈希文件 ID 与展示元数据；原始 `wjid`、下载 URL、Cookie 和 CSRF 不出 Rust。接口一次最多取 200 条，恰好 200 条时无法证明无下一页，因此返回 `complete=false,status=partial` 和明确提示，终端验收不将它记为通过。

Runtime 先要求同账号 Identity/Learn 证明、当前已验证课程选择器及共享 Cookie jar；错误不会被改写成空资料列表。App 的课程卡片新增“课程资料”入口，按选中的真实课程读取、显示加载/空/错态和手动刷新。当前只显示元数据，没有未经证明的下载或预览按钮。

新增的 Rust 定向 fixture 涵盖学生/教师路径与 CSRF、登录页/外来 CSRF 拒绝、成功包与字段校验、200 条上限、重复项、Runtime 账号/选择器与隐藏原始文件 ID、CLI 无课程选择器的未验证结果；新增 Flutter 定向用例涵盖展示、刷新、错误重试、会话过期提示和 DTO 边界。macOS Debug 同 Runtime 验收目录也新增 `learn_files`：若没有本轮真实课程选择器，记为依赖阻塞，不会把缺少样本记成通过。测试、定向分析、离线依赖计划、macOS Debug 构建及签名校验通过。历史计划仅列出 Identity、WebVPN、Learn 会话、课程列表和首门课资料五个依赖项，没有登录或发送校园请求。

本次没有运行中的已登录 App 会话，也没有在新构建上发起真实账号课程资料请求；上述逐项通过的本地用例不代表全套测试在最终源码上重跑，也不代表线上可用。若后续只验证 Shuimuli App 的展示，应在 App 已登录的同一 Runtime 中检查课程卡片的资料数量、标题和空/错态；此类 App 集成结果不能替代 TsinghuaKit 后端验收。当前 Rust 后端只读验收请按 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md) 执行。若结果正好 200 条，需先确认服务端分页协议，不能放宽完整性判断。
