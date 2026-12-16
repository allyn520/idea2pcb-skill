# PCB → 制造文件链路预研（C-03）

> 日期：2026-12-16 ｜ 客户端：嘉立创 EDA 专业版 V4.1.128 ｜ 状态：**预研（尚未实跑）**
> 依据：客户端内置 `lceda-pro doc api`（与官方在线文档同源）+ 官方在线文档页面（见文末链接，均已 HTTP 200 复核）。
> 声明：本文只是把链路步骤、API 签名、限制与失败回退写清楚；**PCB 布局布线 / DRC / Gerber 导出尚未在仓库内跑通**，验收表 F8 仍为「未实现」，不得拿本文当"已验证"。

## 1. 目标链路（原理图 → 制造文件）

| 步 | 动作 | 主 API | 当前状态 |
|---|---|---|---|
| 0 | 新建唯一工程 + UUID 回读 | `DMT_Project.createProject` → `openProject` → `getCurrentProjectInfo` | ✅ 已验证（C-01，`verify/run_verify.js:72-119`） |
| 1 | 建原理图页、放器件、连线、DRC | `DMT_Schematic.createSchematic`、`sch_SourcePrimitiveComponent.add`、`sch_PrimitiveWire.create`、`sch_Drc.check` | ✅ 已验证（`verify/verify_result.json`） |
| 2 | 建 PCB 并激活 PCB 文档 | `DMT_Pcb.createPcb(boardName?)` → `DMT_Pcb.getPcbInfo(uuid)` 回读 → `DMT_EditorControl.openDocument` / `waitForDocumentReady` / `activateDocument` | ⏳ 未跑 |
| 3 | 把原理图变更导入 PCB | `PCB_Document.importChanges(uuid?, force?)`（无头必须 `force=true`）→ 回读 `pcb_PrimitiveComponent` / `pcb_Net.getNetlist` | ⏳ 未跑 |
| 4 | 布局（可选） | `PCB_Document.startAutoLayout()`（BETA，作业模型）→ `getAutoJobStatus(jobId)` | ⏳ 未跑 |
| 5 | 自动布线 | `PCB_Document.startAutoRouting(props?)`（BETA，作业模型）→ 轮询 `getAutoJobStatus` / `getAutoJobLog`，必要时 `cancelAutoJob` | ⏳ 未跑 |
| 6 | PCB DRC 与复测 | `PCB_Drc.check(strict, userInterface, includeVerboseError)` | ⏳ 未跑 |
| 7 | 导出 Gerber / BOM / 坐标文件 | `PCB_ManufactureData.getGerberFile` / `getBomFile` / `getPickAndPlaceFile` → `SYS_FileSystem.saveFile(file, fileName)` | ⏳ 未跑 |
| 8 | 生成下单页 URL + 截图核价 | `PCB_ManufactureData.getPcbOrderUrl()` / `getSmtComponentsOrderUrl()` → `SYS_Window.open(url)` → 人工截图存 `output/` | ⏳ 未跑 |

## 2. 逐步 API 说明（签名以 `lceda-pro doc api` 当日查询为准）

### 步 2 · 创建并激活 PCB 文档

- **`DMT_Pcb.createPcb(boardName?: string): Promise<string | undefined>`**（`visibility: public`，async）
  - 返回 PCB UUID；`undefined` 表示创建失败。
  - 备注：`boardName` 省略时不指定 Board 归属；创建后**必须回读** `DMT_Pcb.getPcbInfo(pcbUuid)` 的 `parentBoardName` 再使用——为 `undefined` 即游离 PCB；确需归属某块 Board 时显式调 `DMT_Board.createBoard`，不要未经回读就假定归属已建立（否则后续按名字选文档会命错对象）。
  - 工程树异步更新：创建/改名/移动/删除后读到旧数据，先 `DMT_Project.waitForReady()` 再重试。
- **激活文档**（`importChanges` 官方示例给出的顺序）：`const [pcb] = await eda.dmt_Pcb.getAllPcbsInfo()` → `openDocument(pcb.uuid)` → `waitForDocumentReady(tabId)` → `activateDocument(tabId)`；任一步失败立即中止。

### 步 3 · 原理图变更导入 PCB

- **`PCB_Document.importChanges(uuid?: string, force?: boolean): Promise<boolean>`**（public，async）
  - `uuid`：原理图 UUID，默认同一 Board 关联的原理图；`force`：默认 `false`，无头会话必须传 `true`（跳过确认并等待导入完成）。
  - 交互模式返回 `true` 仅表示"已发起确认流程"，**不代表已应用**；无头用 `force=true`。
  - 返回 `false` = 调用失败或游离 PCB 未指定原理图 UUID。
- **导入后强校验**：`pcb_PrimitiveComponent.getAllPrimitiveId()` + `pcb_PrimitiveComponent.get(ids)` 核对位号；`pcb_Net.getNetlist()` 核对引脚网络。结果未刷新时重查，不重复发起导入。

### 步 4 · 自动布局（BETA）

- **`PCB_Document.startAutoLayout(): Promise<ISYS_JobHandle>`**（BETA，async；ADD since v4.1.79）
  - 立即返回 `{ jobId }`、不阻塞；用 `getAutoJobStatus(jobId)` 查进度、`cancelAutoJob(jobId)` 取消。
  - 与自动布线共用状态/取消/日志接口。
  - 是否作为必经步骤：**否**。P1 先用固定坐标摆放 + 自动布线跑通，布局只是可选优化。

### 步 5 · 自动布线（关键限制所在）

- **`PCB_Document.startAutoRouting(props?: IPCB_AutoRoutingProps): Promise<ISYS_JobHandle>`**（BETA，async；ADD since v4.1.79）
  - 立即返回作业句柄 `{ jobId }`，任务寿命与调用寿命解耦；状态用 `getAutoJobStatus(jobId)`，取消用 `cancelAutoJob(jobId)`，日志用 `getAutoJobLog(jobId)`。
  - 入参 `IPCB_AutoRoutingProps`：
    | 字段 | 类型 | 说明 |
    |---|---|---|
    | `RoutingNets` | `"selected" \| "selectedComponents" \| string[]` | 布线网络；**仅常规引擎有效**，极速引擎不参与 |
    | `cornerStyle` | `DEGREE_45(0) \| DEGREE_90(1)` | 拐角风格；仅常规引擎 |
    | `existingPrimitiveMode` | `KEEP \| REMOVE` | 已有导线/过孔处理方式 |
    | `optimization` | `FASTER(0) \| COMPLETION(1) \| ULTRA_FAST(2)` | 效果优先级；**官方推荐 CLI 用 `ULTRA_FAST` + `engineConfig`** |
    | `engineConfig` | `IPCB_AutoRouteEngineConfig` | 极速模式布线配置（`layers` 数组、`classes`、`pairClasses`、`skipNets` 等；单位为 mil） |
    | `layers` | `Array<TPCB_LayersOfCopper>` | 布线图层（仅常规引擎；传停用层会被静默忽略） |
    | `ignoreNets` | `string[]` | 忽略网络（仅常规引擎） |
  - **前置条件**：自动布线只作用于**当前激活的 PCB 文档**。未打开并激活目标 PCB 时，作业可能停在 fan-out 阶段不再推进；新内核会在启动前直接抛 `SYS_ApiError.code === DOCUMENT_NOT_ACTIVE`（本接口会补成带修复步骤的提示）。
  - **提交语义**：几何只在作业正常结束（`state === completed`）时提交；`cancelAutoJob` 或超时中断都会**丢弃**已算出的走线/过孔。要保住结果：轮询到 `completed`，或用 `RoutingNets` 按网络分批布线。
  - **参数校验**：极速引擎在启动前校验 `engineConfig` 图层结构（`layers` 为数组且每项带数字型 `id`；`classes[].layers` / `pairClasses[].layers` 为数字数组），不合法立即抛 `INVALID_PARAM`，不会先返回 jobId 再静默失败。极速引擎下 `RoutingNets / cornerStyle / layers / ignoreNets` **不参与**，网络范围由 `engineConfig.classes / skipNets` 控制。
- **`PCB_Document.getAutoJobStatus(jobId: string): Promise<ISYS_JobStatus>`**（BETA）
  - 返回字段：`jobId`、`state ∈ queued | running | completed | canceled | failed`、`progress`（0–100 整数）、`error? { code, message }`、`partial?`（中间结果是否已提交）；作业不存在时返回 `undefined`。
- **`PCB_Document.getAutoJobLog(jobId: string): Promise<IPCB_AutoJobSnapshot>`**（BETA）：立即返回主线程缓存快照（`logs` / `result` / `progress`），布线进行中也可调用；`ULTRA_FAST` 下 `result` 恒为 `null`、`logs` 为过程日志。
- **`PCB_Document.cancelAutoJob(jobId: string): Promise<boolean>`**（BETA）：`ULTRA_FAST` 为协作式取消——置取消标记后立即返回 `true`，引擎在下一个检查点退出。

#### 900 秒上限（写清楚属于哪个接口）

- 阻塞式 **`PCB_Document.autoRouting(props?)`**（BETA）存在**固定 900 秒（15 分钟）硬上限**，CLI 的 `--timeout` **无法覆盖**；超时/失败/取消都不会提交中间几何（超时后调用 `save()` 图元可能仍是 0/0）；且该接口**不支持 `ULTRA_FAST`**（传了抛 `INVALID_PARAM`）。源码版本：ADD since EDA v3.2.150 / v4.1.66。
- 结论：**我们的编排一律用作业模型 `startAutoRouting`，不用阻塞式 `autoRouting`**。作业模型本身用 `getAutoJobStatus` 掌握终态；我们在轮询层再加自己的看门狗（建议 900 s）——到点未 `completed` 就 `cancelAutoJob(jobId)`（几何不落盘）并按失败回退处理。

#### 自动布线失败回退（编排伪代码约定）

```
1) 前置检查：已激活 PCB 文档（openDocument → waitForDocumentReady → activateDocument），否则先激活
2) 启动前先查表：layers 只取 layerStatus === 1 的 SIGNAL 层；netClasses / diffPairs / 规则宽度从
   pcb_Drc.getAllNetClasses() / getAllDifferentialPairs() / getCurrentRuleConfiguration() / getNetRules() 读真实值
3) startAutoRouting({ optimization: ULTRA_FAST, engineConfig: {...} }) → jobId
4) 轮询 getAutoJobStatus(jobId)，间隔 1–3 s，同时累计看门狗 ≤ 900 s：
   - state === completed → 进入 DRC 复测
   - state === failed     → 记录 error.code / message；回退方案 A：改用常规引擎（optimization: COMPLETION/FASTER）
   - state === canceled 或看门狗超时 → cancelAutoJob(jobId) 兜底；回退方案 B：RoutingNets 按网络单网/分批布线
   - state === running 且 progress 长时间（如 120 s）不涨 → cancelAutoJob → 回退方案 B
5) 捕获异常：
   - DOCUMENT_NOT_ACTIVE → 重新 openDocument/waitForDocumentReady/activateDocument 后重试 1 次，仍失败则 FAIL
   - INVALID_PARAM → 不猜参数，原样记录 details.field，立即 FAIL 并交人工
   - 任何回退都写进出厂报告的"未自动解决 / 人工确认"栏，不静默降级
6) 任何情况下：失败/取消后重读 PCB 图元数，若与启动前不一致 → 标记"画布可能残留"并 FAIL，不继续导出
```

- **兜底原则**：自动布线失败 ≠ 可以交付。最差情况是在出厂报告中写 `status: reject` + 原因"自动布线未布通，需人工布线"，而不是用"部分布线"冒充成功。

### 步 6 · PCB DRC

- **`PCB_Drc.check(strict: boolean, userInterface: boolean, includeVerboseError: boolean): Promise<boolean | Array<any>>`**（BETA）
  - 门禁布尔模式：`check(true, false, false)` → `boolean`（是否通过）。
  - 详细模式：`check(true, false, true)` → **分组树**；"顶层数组长度 = 错误类别数，不是错误总数"，计数必须递归统计子项，不能拿 `length` 直接当违规数。
  - 我们的判据沿用原理图侧口径：硬错误归零 + 可归属告警逐条列明；**不把 DRC 全绿说成电路正确**。

### 步 7 · 制造文件导出（全部 `visibility: beta`）

| 文件 | API 签名 | 关键注意点 |
|---|---|---|
| Gerber | `PCB_ManufactureData.getGerberFile(fileName?: string, colorSilkscreen?: boolean, unit?: "mm" \| "inch", digitalFormat?: { integerNumber, decimalNumber }, other?: { metallicDrillingInformation, nonMetallicDrillingInformation, drillTable, flyingProbeTestingFile }, layers?: Array<IPCB_ManufactureDataGerberLayerConfig>, objects?: string[]): Promise<File \| undefined>` | 默认参数与编辑器「导出 PCB 制版文件 → 一键导出」一致（单位 `MM`、数字格式 `4:5`、导出板内真实使用层与钻孔层等）；`colorSilkscreen=true` 生成嘉立创专用彩色丝印文件。返回 `undefined` 视为失败 |
| BOM | `PCB_ManufactureData.getBomFile(fileName?: string, fileType?: "xlsx" \| "csv", template?: string, filterOptions?, statistics?, property?, columns?): Promise<File \| undefined>` | **`fileType='csv'` 内容实为带 BOM（`FF FE`）的 UTF-16LE 制表符分隔文本，不是逗号分隔**；按后缀当逗号解析会乱码 |
| 坐标文件 | `PCB_ManufactureData.getPickAndPlaceFile(fileName?: string, fileType?: "xlsx" \| "csv", unit?: "mm" \| "mil"): Promise<File \| undefined>` | 同上：`csv` 为 UTF-16LE TSV；返回文件名**不自动加后缀**，要 `.tsv` 自己传进 `fileName` |
| 保存到本地 | `SYS_FileSystem.saveFile(fileData: File \| Blob, fileName: string)` | 三份文件导出后统一用它落盘到 `output/` |

### 步 8 · 下单页 URL 与核价

- **`PCB_ManufactureData.getPcbOrderUrl(): Promise<string | undefined>`**（BETA，ADD since v4.1.115）：静默执行，不弹窗、**不检查 DRC**、下单确认自动通过，返回下单页 URL；未通过下单检查或未达条件返回 `undefined`。编辑器不会自动打开，用 `SYS_Window.open(url)`。
- **`PCB_ManufactureData.getSmtComponentsOrderUrl(): Promise<string | undefined>`**（BETA，ADD since v4.1.115）：静默执行，器件标准化自动跳过，返回 SMT 元件下单页 URL。
- 旧接口 `placePcbOrder` / `placeSmtComponentsOrder` 保留原行为，不采用。
- 下单前必须人工打开页面**截图核价**存 `output/`；官方价格以页面为准。

## 3. 失败回退矩阵（汇总）

| 失败点 | 处理 | 是否允许继续 |
|---|---|---|
| `createPcb` 返回 `undefined` / 回读 `parentBoardName` 非预期 | 中止，记录返回值 | ❌ |
| `importChanges` 返回 `false` 或回读位号/网络不符 | 等 `waitForReady` 后重查一次；仍不符中止 | ❌ |
| `startAutoRouting` 抛 `DOCUMENT_NOT_ACTIVE` | 重新激活 PCB 文档后重试 1 次 | 仅重试成功时 |
| `startAutoRouting` 抛 `INVALID_PARAM` | 记录 `details.field`，立即 FAIL，不自动猜参数 | ❌ |
| 作业 `failed` | 记录 `error`，回退常规引擎 / 分网布线；仍失败则 reject | 仅回退成功时 |
| 看门狗超时 / `canceled` | `cancelAutoJob` 兜底；回退分网布线；确认图元数与启动前一致 | 仅回退成功时 |
| `getGerberFile` / `getBomFile` / `getPickAndPlaceFile` 返回 `undefined` | 重试 1 次；仍失败则 FAIL，不拿空文件充数 | ❌ |
| `getPcbOrderUrl` / `getSmtComponentsOrderUrl` 返回 `undefined` | 判定"下单检查未通过"，列缺失项人工处理 | ❌ |

## 4. 官方文档链接（2026-12-16 全部 HTTP 200 复核）

| 内容 | 链接 |
|---|---|
| `DMT_Pcb.createPcb` | https://prodocs.lceda.cn/cn/api/reference/pro-api.dmt_pcb.createpcb.html |
| `PCB_Document` 类（`importChanges` / `getAutoJobStatus` / `cancelAutoJob` 等） | https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_document.html |
| `PCB_Document.importChanges` | https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_document.importchanges.html |
| `PCB_Document.startAutoRouting`（作业模型，BETA） | https://prodocs.easyeda.com/cn/api/reference/pro-api.pcb_document.startautorouting.html |
| `PCB_Document.autoRouting`（阻塞式，900 s 硬上限） | https://prodocs.easyeda.com/cn/api/reference/pro-api.pcb_document.autorouting.html |
| `PCB_Document.getAutoJobStatus` | https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_document.getautojobstatus.html |
| `PCB_Document.cancelAutoJob` | https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_document.cancelautojob.html |
| `PCB_Document.getAutoJobLog` | https://prodocs.easyeda.com/cn/api/reference/pro-api.pcb_document.getautojoblog.html |
| `PCB_Document.startAutoLayout`（BETA） | https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_document.startautolayout.html |
| `PCB_Drc` 类 / `PCB_Drc.check`（含详细模式重载） | https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_drc.html · https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_drc.check.html · https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_drc.check_1.html |
| `PCB_ManufactureData` 类 | https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_manufacturedata.html |
| `getGerberFile` | https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_manufacturedata.getgerberfile.html |
| `getBomFile` | https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_manufacturedata.getbomfile.html |
| `getPickAndPlaceFile` | https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_manufacturedata.getpickandplacefile.html |
| `getPcbOrderUrl` | https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_manufacturedata.getpcborderurl.html |
| `getSmtComponentsOrderUrl` | https://prodocs.lceda.cn/cn/api/reference/pro-api.pcb_manufacturedata.getsmtcomponentsorderurl.html |

> BETA 风险提示（官方原文大意）：标注 BETA 的接口"任何功能都可能在后续版本被修改，请不要用于正式环境"。因此编排脚本必须：启动时用 `typeof eda.pcb_Document?.startAutoRouting === 'function'` 等做能力探测，缺 API 就明确 FAIL，不静默跳过。

## 5. 下一步（建议排给 P1/P2）

1. 写 `verify/run_verify_pcb.js`：在 C-01 的新建唯一工程里追加 PCB 步骤（步 2→3→5→6→7），沿用 UUID 回读与步骤化 `steps[]` 日志。
2. 最小可跑配置先用「常规引擎 `COMPLETION` + 默认规则」验证 `importChanges(force=true)` 与 `getAutoJobStatus` 闭环，再切 `ULTRA_FAST` + `engineConfig`。
3. 导出三件套后，把 `output/` 下文件存在且非空写进 `run_verify_pcb.js` 的断言，并补下单页截图核价。
4. 与验收表映射：F8（导出）、F7（报告 UUID）、E2（如用模型编排 PCB 调用）。