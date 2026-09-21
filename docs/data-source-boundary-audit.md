# Campus data source boundary audit

核验日期：2026-09-12（Asia/Singapore）。本文只记录本地代码边界，不包含账号、Cookie、ticket、CSRF、验证码或真实业务数据。

## 结论

`rust/src/services.rs` 现在把内存实现命名为 `FixtureCampusService`。`InMemoryCampusService` 和 `InMemoryData` 只保留为隐藏的兼容别名，避免旧 Rust 调用点在迁移期间失效。fixture 记录位于 `#[cfg(test)]` 的 `fixture_data`，生产构建不会编译这些课程、课表和 todo 内容。

生产构建仍会保留旧 bridge 所需的类型和构造器符号，但 `FixtureCampusService` 的课程、课表、todo、概览、快照和 todo 写操作都会返回明确的 adapter error。这样旧的 demo bridge 即使被直接调用，也只能得到错误状态，不能把空列表或硬编码记录当成真实数据。`rust/tests/public_api.rs` 以非 `cfg(test)` 的集成测试构建验证了这一点，并同时检查了旧 demo bridge 的结果。

`rust/src/campus_live.rs` 的 `UnconfiguredTodoSource` 是 fail-closed 占位源；`UnavailableTodoSource` 只是兼容别名。`CampusLiveDataSource::without_todos` 的读取、创建和状态修改分别返回未配置错误。它不会创建本地 todo，也不会把未配置读取降级成成功的空列表。`rust/src/api/runtime.rs` 的 Learn-only 建立路径现在和完整 source 共用一个构造器：它使用经过 Learn 请求和 CSRF 绑定的 `LearnTodoSource`，并把它接入 `CampusLiveDataSource::new`。Learn-only 路径中的 `RegistrarClient` 只持有同一个 Cookie transport，不代表 Registrar 已认证。

Learn todo 的普通读取对任一 provider failure 返回 adapter error；它不会把失败 provider 过滤成空列表。只有显式的 `CampusTodoReadReport` 才会同时携带已验证记录和 provider failure，供 overview 分区显示错误。

## todo 写入口审计

Rust 的 `CampusDataSource` 和 `CampusTodoSource` 仍保留创建 todo、修改状态的方法，供未来具备真实服务响应契约的适配器实现。当前 `LearnTodoSource` 明确拒绝这两种本地写操作，`UnconfiguredTodoSource` 也明确拒绝这两种操作。

macOS Flutter UI 只把已读取的作业映射为概览卡片。`lib/features/overview/overview_page.dart` 将 `onTodoChanged` 传为 `null`，`lib/features/overview/widgets/overview_cards.dart` 只渲染读取结果；仓库中没有 create-todo、set-status 的 bridge action、按钮或表单。因此 UI 没有显示未实现的 todo 写入口。

## 仍需保持的边界

- `FixtureCampusService` 只能用于 Rust unit-test fixture；新测试应使用 `fixture`、`fixture_on` 和 `FixtureCampusData` 这些明确名称。
- `load_demo_overview`、`load_demo_overview_typed` 和旧 `load_overview` 符号仍由现有 bridge 兼容层保留，但生产构建只能返回错误或 `source=demo`、`status=error` 且没有 overview 的 envelope。产品 runtime 应使用 `CampusRuntime::load_overview`。
- 不应把 `UnavailableTodoSource` 或 `UnconfiguredTodoSource` 接到产品成功状态上；如果真实 todo 写接口将来接入，必须先增加真实请求、认证/session proof、响应解析和失败分类。
