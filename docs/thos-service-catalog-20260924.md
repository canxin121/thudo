# 网上服务大厅服务目录：首批功能扩充（2026-09-24）

Shuimuli 原来只有网上服务大厅「待我处理」，没有 THU Info 的全服务目录。本轮按 `../thu_reference/thu-info-app/packages/thu-info-lib/src/lib/thos-services.ts` 的 `getThosServices` 和对应页面独立实现只读目录：Rust 从固定 THOS 映射向 `/fp/fp/formHome/AllSvsByConditionpage` 提交参考筛选字段，每页 100 条、最多 100 页；完整读取后返回服务编号、名称、部门、类别及是否处于开放时段。服务器导航 URL、Cookie、ticket 和 CSRF 不进 Flutter DTO 或日志。

目录继续绑定同一 Rust Runtime 的 Identity、INFO、账号和 Cookie jar；读取前以 `allNum` 做 THOS 业务证明。只有明确的目标会话失效才允许一次固定 selector 续接，读取 POST 不跟随重定向，也不重发到 Location。列表必须有 `list`、非负 `total` 和正确页号；缺少服务编号/名称、同编号冲突、分页数量变化或读不完都不能当成完整空目录。完整结果可在同账号内存中复用 60 秒，强制刷新跳过缓存，退出进程后不可恢复。

Flutter 的「待我处理」卡片及完整页现可打开「服务目录」。页面显示后台返回的服务、部门和开放时段，支持本地名称/部门搜索、刷新以及明确的加载/错误/不完整状态。目录项当前**仅可浏览**：没有把上游服务 URL 交给前端，也没有把“可办理”误做成已实现的申请/提交动作。后续需要逐服务确认入口、权限和写操作流程。

新增的 Rust fixture 回归覆盖完整两页、参考筛选、字段/重复冲突、不完整分页、同 Runtime 账号绑定与快照、以及终端只接受强制实时完整读取；新增 Flutter 测试覆盖目录展示/搜索/刷新、桥接数据拒绝、从待办卡片进入目录及窄屏布局。所有新增项均通过；未重复运行既有通过项。`cargo check --offline --locked --manifest-path rust/Cargo.toml --lib`、定向 `flutter analyze`、macOS Debug 构建和严格签名校验通过。新 App 产物已启动，尚未在该 App 进程里完成登录后的目录页面验收。

新增 `backend-check` 用例 `thos_services`，计划仅有统一认证、WebVPN、INFO 会话和目录四项。真实只读报告 `.local/backend-check/run-20260923T171940Z-8859bf0b36d44ede80bf3e5ed406ce2d/report.json` 显示四项本轮通过、退出码 0；目录读取到 **41 条**、7 次 HTTP，整轮 26 次 HTTP。该报告的 Rust 构建摘要是 `86f8ddb95eec937e6eadd7f147e4e971cfeb78380a027938b0612b7af20367b9`。其后仅运行 rustfmt 整理手写和代码生成文件，当前 App 源码摘要因此不同；不得将该报告冒充 App 页面验收或声称当前源码又做了一轮线上验收。终端进程已退出，内存会话不可复用。

新闻详情仍有独立失败：在补上已知统一认证动态表单分类并通过两条边界回归后，定向真实报告 `.local/backend-check/run-20260923T165041Z-5f68244930fd4ae396ab40a11934fef8/report.json` 的 `info_detail` 仍为 `info_mapping_rejected`。这证明该已知动态表单不是本次未知映射的完整原因；没有放宽来源白名单或把它计为已修复。

用户另外明确授权助手用独立网络自助账号自行验收。本轮在退出由助手启动的 Debug App 后，使用一个终端 Rust Runtime 人工查看并输入临时图片验证码，执行 `usereg_account`、`usereg_balance`、`usereg_devices` 及必要依赖。报告 `.local/backend-check/run-20260923T172825Z-587d71abd00c4718860b19786f6fe383/report.json` 的六项均 `passed/verified`、退出码 0，源码摘要与当前 Rust `881dee9a94b82887cd26ff23381e1f22933f651865f3e66a10e68f2c864fa964` 一致；设备列表有 1 条。临时验证码图片已删除，没有保存密码、Cookie、票据或验证码。本次没有执行设备断开或校园网连接/断开；报告不代表这些写操作通过。
