# 已知陷阱与对策

> 换台电脑跑不通，多半是撞上这几条。每条都有对策，别用"重启试试"顶。
> 复核日期：2026-12-16，客户端 V4.1.128；代码行号指 `verify/run_verify.js`，日志指 `verify/verify_result.json` 与 `verify/pitfall_probe_20261216.json`。

| # | 陷阱 | 现象 | 对策（代码位置） | 复核证据（2026-12-16） |
|---|---|---|---|---|
| 1 | 画布未落稳就连线 | `sch_PrimitiveWire.create` 失败或静默丢线 | `openDocument` 后先 `waitForDocumentReady` + `sch_Document.waitForAllDocsConsistent`（`run_verify.js:145-150`）；连线函数自带 3 次退避重试（`192-203`） | `verify_result.json`：`openDocument` ok（1046 ms），SIG/GND 两条线均 `attempt=1` 成功；每次 DRC 前均调 `waitForAllDocsConsistent`（`182/219/234`） |
| 2 | 工程切换静默失败 | 历史实测：会话里已有工程打开时，`dmt_Project.openProject` 的切换**不可靠**（曾返回 false / 当前工程不变），后续写入会落进旧工程 | **C-01 起不再复用当前工程**：每次新建带时间戳的唯一工程 → `openProject` → `waitForReady` → 回读 `getCurrentProjectInfo` 比对 UUID，不一致立即中止（`run_verify.js:72-119`） | `verify_result.json`：运行前已开旧工程 `Idea2PCB_验证_1797383940947`（`cac78f…`），实际写入新工程 `Idea2PCB_验证_20261216143341_1k0t`（`8038c0…`），`project.uuidReadbackMatched=true`、`verifyProjectUuid` ok。注：本次 `openProjectReturned=true`，故不再写"必返回 false"，只写"切工程不可靠" |
| 3 | 异步刷新约 1 秒 | 写完立刻读网表 / DRC 拿到旧快照 | 只把官方等待屏障当同步手段：`waitForReady`（`87`）、`waitForDocumentReady`（`147`）、`waitForAllDocsConsistent`（`148/182/219/234`）。固定 `sleep` 只用于重试退避（`98/200`），**不**当同步屏障 | `verify_result.json`：`consistent_before / consistent_mid / consistent_after` 三步全 ok；`drc_stage0/1/2` 分别取到悬空 6→2→0 |
| 4 | 直接改 `.eprj3` | 编辑器与磁盘双向同步，工程损坏 | 只走 Source API，不改工程文件 | `run_verify.js` 全文无文件读写 API，仅调用 `eda.*`（`grep` 复核：无 `require` / `fs` / `writeFile`） |
| 5 | 命令行 32KB 上限 | 长脚本被截断 | 走 `--code-file`，不要塞 `--code` | 本脚本 11,706 字节（<32KB），快速开始命令 #2 用 `--code-file` 跑通，产出 `verify_result.json`（9,582 字节合法 JSON） |
| 6 | PowerShell 抓不到 stdout | 输出为空、看起来像没执行 | 用 `\| Out-String` 或 `\| Set-Content -Encoding UTF8`；注意 `lceda-pro` 的 stderr 可能先冒一行 crashpad 噪声，**不影响**管道里的 stdout JSON，解析时按"含 `sessionId` / 以 `{` 开头的行"过滤 | 本次实际命令 `lceda-pro invoke --session … --code-file ".\verify\run_verify.js" --timeout 300000 \| Set-Content -Encoding UTF8 ".\verify\verify_result.json"` 产出合法 JSON；`run_verify.js:11-12` 头部注释亦写明 |
| 7 | `batchSearchDevices` 本机不可用 | 返回 `INTERNAL_ERROR`：`unexpected batch-search response shape: "result.lists" is not an array` | 降级为 `searchByProperties` 按 C 编号精确检索（`run_verify.js:43`）；`getByLcscIds` 反查待补（验收表 S1） | `verify/pitfall_probe_20261216.json`（由 `verify/pitfall_probe.js` 于 22:43 实测）复现同一报错；`verify_result.json` 选型 2/2 命中（C25804 / C14663） |
| 8 | 关键词模糊检索不可信 | 开发期观察：搜 `10k 0603` 曾返回排阻、电位器甚至社区伪编号 `C99xxxxxxx` | 一律用立创 C 编号（`supplierId`）精确检索，不用关键词直接下单 | **待复核**：本机 V4.1.128 的模糊检索入口 `batchSearchDevices` 直接报错（见 #7），本次未能复现错配样本，仓库内也无开发期原始日志；保留为风险提示，不计入已验证结论 |
| 9 | 器件库元数据不一致 | 残留 `ATTRMATCHCODE` 告警（属性匹配类，库元数据告警），strict DRC boolean = `false` | 归 `platform` 类告警写入出厂报告，不阻塞放行；验收看「硬错误=0 + 悬空引脚=0 + 残留告警可归属」（`run_verify.js:249-256`） | `verify_result.json`：`drc[2].rules=["ATTRMATCHCODE"]`（1 条，对象 `C1($1I4)`），`strictGateBoolean=false`，但 `gates.fabrication.ok=true`（硬错误 0、悬空 0） |
| 10 | `getAllProjectsUuid()` 返回 0 | 半离线本地工程不在列表中 | 不要用它枚举工程；只用 `getCurrentProjectInfo()` 读当前工程 + 脚本自建工程（`run_verify.js:73/88/106`） | `verify/pitfall_probe_20261216.json`：调用返回 `[]`（count=0），而当时会话里明明有旧工程 + 新工程（见 `verify_result.json` 的 `project.previouslyOpen` 与 `project.uuid`） |

## 复现验证

```powershell
# 1) 开无头会话（输出里含 {"ok":true,...,"sessionId":"..."}，stderr 可能有一行 crashpad 提示，忽略）
lceda-pro open --headless true | Out-String

# 2) 原理图侧最小闭环（自动新建带时间戳唯一工程 + UUID 回读）
lceda-pro invoke --session <SESSION_ID> --code-file ".\verify\run_verify.js" --timeout 300000 | Set-Content -Encoding UTF8 ".\verify\verify_result.json"

# 3) 陷阱 #7 / #10 探针（只读）
lceda-pro invoke --session <SESSION_ID> --code-file ".\verify\pitfall_probe.js" --timeout 120000 | Set-Content -Encoding UTF8 ".\verify\pitfall_probe_20261216.json"
```