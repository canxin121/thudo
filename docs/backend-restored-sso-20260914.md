# 持久化会话恢复链路继续修复（2026-09-14）

> 历史工具说明：本文提及的 Shuimuli 后端检查命令/脚本已迁移并退休，不是当前指引；Rust 后端回归与真实只读验收请参照 [TsinghuaKit 后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

## 基线

本轮开始时：62 个后端回归均已 passed；全部保留且不重跑。App 正在运行，恢复诊断 restored。Portal 最后失败原因为 portal_resume_identity_failure。校园卡与 Identity 原有 live 记录不因门户修复而重测。

继续核对 GitHub 当前 THUInfo：e684cf63bb76835fe6f86b6f81a766fedf038a4c（2026-09-12T11:20:34Z）。core.ts、schedule.ts、card.ts、strings.ts 与上一轮参考副本一致。

## 已得到的真实根节点证据

首次细化阶段后的 live 批次返回 portal_identity_entry_password_form：在 WebVPN 新登录链路的 Identity 密码表单停止，还没有进入 INFO 目标应用的 SSO。该返回不能被当成课表解析失败，也不能当成所有服务 Cookie 同时失效。Identity 的原有 passed 项没有重跑；下游仅记录 prerequisite_unavailable，不请求真实数据。

## Rust 变更

1. portal_resume.rs 区分首次登录和恢复：恢复从目标 INFO 应用的 Identity 入口开始，不重新打开 WebVPN 新登录链路。实际密码表单、验证码、二次认证、明确失效继续失败关闭，不提供密码、不重放 POST。导航成功后仍需 INFO CSRF 与当前用户绑定证明。
2. identity_client.rs / portal_resume.rs / live_validation.rs 用固定阶段枚举区分 WebVPN、OAuth、Identity 新登录/目标登录/已提交页；只返回固定 reason，不返回 URL、表单值或页面片段。
3. session_persistence.rs 将已使用的设备指纹作为兼容可选元数据保存；旧快照仍可恢复，优先使用已有指纹。密码、一次性 ticket、CSRF 和页面内容不加入恢复元数据。
4. runtime.rs 在验证完全失败或全部跳过时不再无条件覆盖恢复快照。只有取得新服务证明且 ledger 写入成功才提交验证产生的新状态。
5. portal_resume.rs 与现有 Identity 的 WebVPN 路径规则对齐，允许已知映射中的单次 %2F 路径分隔符编码，不改发服务端 URL；其他映射、双重编码、编码点段和反斜杠继续拒绝。

## 本地回归

当时仅按定向方式执行新增用例；之前 passed 项未重跑。新用例覆盖固定阶段脱敏、设备绑定元数据、恢复直达目标 SSO、密码表单不提交不重启登录链、失败/跳过批次禁止保存，以及编码映射正反例。当前 Rust 回归入口归 TsinghuaKit 管理，见 [后端验收指南](../../TsinghuaKit/docs/backend-check.md)。

真实结果与构建核对资料：.local/thuinfo-root-20260914/。其 before/ 仅保存源码；live-*.json 仅有 case 名称与允许的 status、attempts、category、reason、updated_at。未保存任何真实响应正文或课程/成绩/交易数据。

最终线上结果将在验证结束后补充。离线通过和编译成功本身不意味着全部校园功能已可用。
