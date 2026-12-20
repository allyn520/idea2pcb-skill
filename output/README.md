# output/ —— 制造文件与核价证据

> R-4（2026-12-19）起：生成这些文件的脚本属于**可选后续模块**——只有用户明确说「继续」才触发；入口都带 `-UserSaidContinue`（不带则退出码 3 跳过）：`verify/run_verify_pcb.ps1 -UserSaidContinue`、`agent/build_factory_report.ps1 -UserSaidContinue`。

| 文件 | 来源 | 要求 |
|---|---|---|
| `gerber_sample.zip` | `verify/run_verify_pcb.ps1`（`PCB_ManufactureData.getGerberFile`） | 当前样本 10267 B；含 GTL/GBL/GTO/GBO/GTS/GBS/GTP/GKO/钻孔/FlyingProbeTesting/下单必读 |
| `bom_sample.csv` | 同上（`getBomFile('bom_sample','csv')`） | 当前样本 494 B，UTF-16LE TSV（不是逗号分隔）；含 C14663×1、C25804×2 |
| `pick_place_sample.csv` | 同上（`getPickAndPlaceFile('pick_place_sample','csv','mm')`） | 当前样本 1458 B，UTF-16LE TSV 坐标文件，与 BOM 位号一致 |
| `factory_report.json` | `agent/build_factory_report.ps1`（原理图侧样本） | 过 `schemas/factory_report.schema.json` 校验；签核栏为待老板签正式状态（`status=conditional_pass`、`signed_by=""`、`pending_approval_by="老板"`、`approval_requested_at` 有时间戳） |
| `quote_*.png` | 下单页截图 | **尚未产出**：匿名打开下单 URL 被登录页拦截（见 `evidence/pcb_order_page_20261217.png`）；登录后截图需含日期、层数、尺寸、价格，截完关闭，不支付不下单 |

## 出厂报告签核说明（三行）

- 谁有权签：只有**老板**有权签核 `output/factory_report.json`；员工与 AI Agent 不代签，`signed_by` 保持空字符串。
- 怎么签：老板在验收时回复「**通过 / 不通过 + 一句理由**」即视为签核指令；一句话回复即可生效。
- 签后如何回填：24 小时内将 `signoff.signed_by` 填为 `老板`、`signoff.signed_at` 填实际签核时间，并按措辞把 `status` 升为 `pass`（明确通过）或保持 `conditional_pass`（有条件通过），同时在 `risks_accepted` / `note` 记录理由；待签字段标记为已处理。

**红线**：任何对外报价一律以官方下单页实时价格为准，仓库里的价格表只是口径参考。
