# 已知陷阱与对策

> 换台电脑跑不通，多半是撞上这几条。每条都有对策，别用"重启试试"顶。
> 复核日期：2026-12-16，客户端 V4.1.128（#13 补于 2026-12-18）；代码行号指 `verify/run_verify.js`，日志指 `verify/verify_result.json` 与 `verify/pitfall_probe_20261216.json`。

| # | 陷阱 | 现象 | 对策（代码位置） | 复核证据（2026-12-16） |
|---|---|---|---|---|
| 1 | 画布未落稳就连线 | `sch_PrimitiveWire.create` 失败或静默丢线 | `openDocument` 后先 `waitForDocumentReady` + `sch_Document.waitForAllDocsConsistent`（`run_verify.js:145-150`）；连线函数自带 3 次退避重试（`192-203`） | `verify_result.json`：`openDocument` ok（1046 ms），SIG/GND 两条线均 `attempt=1` 成功；每次 DRC 前均调 `waitForAllDocsConsistent`（`182/219/234`） |
| 2 | 工程切换静默失败 | 历史实测：会话里已有工程打开时，`dmt_Project.openProject` 的切换**不可靠**（曾返回 false / 当前工程不变），后续写入会落进旧工程 | **C-01 起不再复用当前工程**：每次新建带时间戳的唯一工程 → `openProject` → `waitForReady` → 回读 `getCurrentProjectInfo` 比对 UUID，不一致立即中止（`run_verify.js:72-119`） | `verify_result.json`：运行前已开旧工程 `Idea2PCB_验证_1797383940947`（`cac78f…`），实际写入新工程 `Idea2PCB_验证_20261216143341_1k0t`（`8038c0…`），`project.uuidReadbackMatched=true`、`verifyProjectUuid` ok。注：本次 `openProjectReturned=true`，故不再写"必返回 false"，只写"切工程不可靠" |
| 3 | 异步刷新约 1 秒 | 写完立刻读网表 / DRC 拿到旧快照 | 只把官方等待屏障当同步手段：`waitForReady`（`87`）、`waitForDocumentReady`（`147`）、`waitForAllDocsConsistent`（`148/182/219/234`）。固定 `sleep` 只用于重试退避（`98/200`），**不**当同步屏障 | `verify_result.json`：`consistent_before / consistent_mid / consistent_after` 三步全 ok；`drc_stage0/1/2` 分别取到悬空 6→2→0 |
| 4 | 直接改 `.eprj3` | 编辑器与磁盘双向同步，工程损坏 | 只走 Source API，不改工程文件 | `run_verify.js` 全文无文件读写 API，仅调用 `eda.*`（`grep` 复核：无 `require` / `fs` / `writeFile`） |
| 5 | 命令行 32KB 上限 | 长脚本被截断 | 走 `--code-file`，不要塞 `--code` | 本脚本 11,706 字节（<32KB），快速开始命令 #2 用 `--code-file` 跑通，产出 `verify_result.json`（9,582 字节合法 JSON） |
| 6 | PowerShell 抓不到 stdout | 输出为空、看起来像没执行 | 用 `\| Out-String` 或 `\| Set-Content -Encoding UTF8`；注意 `lceda-pro` 的 stderr 可能先冒一行 crashpad 噪声，**不影响**管道里的 stdout JSON，解析时按"含 `sessionId` / 以 `{` 开头的行"过滤 | 本次实际命令 `lceda-pro invoke --session … --code-file ".\verify\run_verify.js" --timeout 300000 \| Set-Content -Encoding UTF8 ".\verify\verify_result.json"` 产出合法 JSON；`run_verify.js:11-12` 头部注释亦写明 |
| 7 | `batchSearchDevices` 本机不可用 | 返回 `INTERNAL_ERROR`：`unexpected batch-search response shape: "result.lists" is not an array` | 降级为 `searchByProperties` 按 C 编号精确检索（`run_verify.js:43`）；`getByLcscIds` 反查待补（验收表 S1） | `verify/pitfall_probe_20261216.json`（由 `verify/pitfall_probe.js` 于 22:43 实测）复现同一报错；`verify_result.json` 选型 2/2 命中（C25804 / C14663） |
| 8 | 关键词模糊检索不可信 | 开发期观察：搜 `10k 0603` 曾返回排阻、电位器甚至社区伪编号 `C99xxxxxxx` | 一律用立创 C 编号（`supplierId`）精确检索，不用关键词直接下单 | **待复核**：本机 V4.1.128 的模糊检索入口 `batchSearchDevices` 直接报错（见 #7），本次未能复现错配样本，仓库内也无开发期原始日志；保留为风险提示，不计入已验证结论。2026-12-25：`docs/作品说明书.md` 8.4 曾按「真实发现」写，已按本条降级为「未复现、不计入已验证」，与验收表 S6（未实现）同口径 |
| 9 | 器件库元数据不一致 | 残留 `ATTRMATCHCODE` 告警（属性匹配类，库元数据告警），strict DRC boolean = `false` | 归 `platform` 类告警写入出厂报告，不阻塞放行；验收看「硬错误=0 + 悬空引脚=0 + 残留告警可归属」（`run_verify.js:249-256`） | `verify_result.json`：`drc[2].rules=["ATTRMATCHCODE"]`（1 条，对象 `C1($1I4)`），`strictGateBoolean=false`，但 `gates.fabrication.ok=true`（硬错误 0、悬空 0） |
| 10 | `getAllProjectsUuid()` 返回 0 | 半离线本地工程不在列表中 | 不要用它枚举工程；只用 `getCurrentProjectInfo()` 读当前工程 + 脚本自建工程（`run_verify.js:73/88/106`） | `verify/pitfall_probe_20261216.json`：调用返回 `[]`（count=0），而当时会话里明明有旧工程 + 新工程（见 `verify_result.json` 的 `project.previouslyOpen` 与 `project.uuid`） |
| 11 | 游离 PCB 导入变更返回 false / 板框画到器件下方 | `importChanges(schUuid,true)` 返回 false；或自动布线作业 completed 但 0 根线，`getAutoJobLog` 出现 `sealed precheck` / 常规引擎提示 `Pin ... is outside the board outline` | 先用 `DMT_Board.createBoard(schUuid, pcbUuid)` 把原理图与新 PCB 绑定，再 `openDocument → waitForDocumentReady → activateDocument → importChanges`；板框用 `MathPolygon.createPolygon(['R', minX, maxY, w, h, 0, 0])`（`R` 的锚点是**左上角**，板坐标 Y 向上为正，传 `maxY` 而不是 `minY`），见 `verify/run_verify_pcb.js` | 2026-12-17 `verify_pcb_result.json`：`linkSchematicAndPcbToBoard` / `importChanges` 全 ok，`createBoardOutline.source=["R",-150,-150,800,300,0,0]`，极速引擎 `autoRoute` completed，`pcbDrcCheck` boolGate=true、详情 0 类；修正前复现过 `sealed precheck` 与 0 导线 |
| 12 | 极速引擎 `engineConfig.classes` 为空 / 导出文件用 CLI 保存弹窗 | `engineConfig` 缺 `classes` 时作业 completed 但没有任何线；`SYS_FileSystem.saveFile` 在无头 CLI 下弹保存框；JS 环境无 `process/require/fs` | `classes` 从器件焊盘收集网络名（如 `[{name:'ALL',nets:['SIG','GND'],width:10}]`），`layers` 只取 `type==='SIGNAL' && layerStatus===1`；导出用 `File.arrayBuffer()` 转 base64 随 invoke 返回，PowerShell 解码写盘 `output/` 并从结果移除 base64，见 `verify/run_verify_pcb.js` / `run_verify_pcb.ps1` | 2026-12-17 `verify_pcb_result.json`：`files` 含 gerber 10267 B / bom 494 B / pick_place 1458 B；`order.paid=false, ordered=false` |
| 13 | 三套离线自测脚本 `#requires -Version 7.0`，Windows PowerShell 5.1 直接拒跑 | 用 `powershell.exe -File agent/selftest.ps1` 运行时报：`The script 'selftest.ps1' cannot be run because it contained a "#requires" statement for Windows PowerShell 7.0 ... currently running version ... 5.1`（错误码 `ScriptRequiresUnmatchedPSVersion`，退出码 1），脚本一行都不执行 | 用 PowerShell 7（`pwsh -NoProfile -File agent/selftest*.ps1`）；安装命令 `winget install --id Microsoft.PowerShell --source winget`，官方说明 https://learn.microsoft.com/zh-cn/powershell/scripting/install/installing-powershell-on-windows 。兼容入口 `agent/run_all.ps1` 无 `#requires` 版本限制：PS5.1 下检测到 `pwsh` 会自动转交，未安装时打印安装指引并**退出码 2（本机实测）**；"自动转交"路径已在装有 pwsh 的执行环境实测通过（PS5.1 启动 → 转交 pwsh → 三套 22/17/27 全过），但**普通桌面会话（无 pwsh）只能走退出码 2 分支**，自测需自行装好 pwsh 才能复跑；无 pwsh 时可用 README「三条命令跑通」+ 总监结构校验替代 | 2026-12-18 总监复检与员工本机 `powershell.exe -NoProfile -File .\agent\selftest.ps1` 实测复现（`ScriptRequiresUnmatchedPSVersion`，退出码 1），现象记录于 `evidence/repo_public_verify_20261218.txt`；`agent/run_all.ps1` 两条分支的实测输出（自动转交 22/17/27 退出码 0；无 pwsh 打印指引退出码 2）见 `evidence/selftest_env_20261218.txt`，其中亦注明本机 pwsh 来自执行环境 sandbox_runtime、非系统级安装 |

## 复现验证（R-4 起：可选后续模块，只有用户明确说「继续」才触发）

```powershell
# 以下命令仅在用户说「继续」之后运行；入口脚本都带 -UserSaidContinue 触发闸（不带则退出码 3 跳过，不启动 EDA）

# 1) 原理图侧最小闭环（包装脚本自动开无头会话、注入「用户已说继续」标记、新建带时间戳唯一工程 + UUID 回读）
pwsh -NoProfile -File .\verify\run_verify.ps1 -UserSaidContinue

# 2) PCB → Gerber / BOM / 坐标 + 下单 URL
pwsh -NoProfile -File .\verify\run_verify_pcb.ps1 -UserSaidContinue

# 3) 陷阱 #7 / #10 探针（只读，2026-12-16 一次性探测已归档 verify/pitfall_probe_20261216.json；
#    重跑前先确认用户说「继续」，并在临时副本首行注入 const __IDEA2PCB_USER_SAID_CONTINUE__ = true; 后交给 lceda-pro invoke）
```

> 2026-12-19 R-4 起不要直接 `lceda-pro invoke` verify/*.js：JS 脚本头部都有守卫，未注入「用户已说继续」标记会直接抛错退出。