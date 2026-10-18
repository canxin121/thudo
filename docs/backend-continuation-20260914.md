# 后端续修与会话验证（2026-09-14）

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

## 起点与范围

本轮读取 AGENTS.md、现有回归 ledger 和允许的脱敏 live/resume 诊断后开始。起点是 92 passed，App 正在运行，恢复诊断为 restored；门户最后失败为 portal_resource_login_required，校园卡为 campus_card_probe_account_missing。历史 Identity passed/attempts=1 未重测。

此前存在已经通过但尚未装入 App 的修复：保留门户资源响应实际给出的 Identity 跳转上下文；不再将脚本中的登录文字当作页面认证失效；校园卡数字账号的无损解析和明确响应错误分类。此次继续这些源码，不重复之前的测试或假称旧 App 已包含新逻辑。

## 本轮新增边界

INFO 资源认证失败新增固定阶段，区分 HTTP 认证拒绝、WebVPN 登录路径、Identity 登录路径和真实登录文档。原有粗粒度 API 保持兼容；Rust Runtime 使用更精确的枚举。诊断从不输出状态正文、URL query、HTML、字段值或账号信息。新增一个只使用本地 loopback 的 backend_repair 测试，证明阶段不丢失、原始正文不外泄且不会继续读取账号或重试。

所有既有 passed 项保持原记录；当时仅执行新增的本地定向用例。93 passed 的离线结果不是线上功能已可用的结论。当前 Rust 回归工具归 TsinghuaKit 管理，见 [后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

## 验证安排

合并已有 pending 源码与本轮诊断后仅构建 Rust framework，检查 ABI 和签名、保留 Dart 源码/二进制。需要安装时才结束旧 App；由新 App 自己恢复私有会话。真实验证仅执行未通过项，根节点失败则停止依赖；已通过项不重复请求。结果按允许字段写入 .local/backend-continuation-20260914/，绝不读取原始会话文件。

实际线上、构建和最终验收结果在完成后补充，不预先宣布成功。

## 最终已确认结果

新增资源认证阶段用例已通过，当前 93 passed、0 failed；本轮开始时的 92 个 passed 条目逐项未改变，也没有执行它们。新 Rust framework 已构建并安装，3,713 个既有原生导出符号保留，严格签名校验通过，Dart 源码、Dart 二进制和生成桥接代码均未修改。构建后的源码摘要与当前源码一致。

必要的原生安装已停止旧 App。随后通过既有 validate_live_once.py 启动 App 并由 Runtime 自行恢复会话的操作被工具安全检查阻止，未绕过该限制、未改用其他途径启动相同受阻操作。本轮真实验证没有执行，也没有新增或改写 live passed 结果。原始会话文件未读取、解析或导出；拒绝自动操作不等价于 Cookie 已失效，不据此要求重新登录。

最终只读核对显示 App 未运行；恢复诊断仍为之前的 restored，不能当成新安装版本已实际重启恢复的证据。最新已有线上根结果仍是 portal_resource_login_required 与 campus_card_probe_account_missing；下游没有新的线上验收。更新后的二进制已安装，但全部线上功能、课程/课表显示仍不能宣布修复完成。

机器核对资料：.local/backend-continuation-20260914/verification-summary.json。其 live_cases 只包含允许的 case 名、status、attempts、category、reason、updated_at，不包含响应内容或个人数据。
