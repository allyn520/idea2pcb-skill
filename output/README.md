# output/ —— 制造文件与核价证据

| 文件 | 来源 | 要求 |
|---|---|---|
| `gerber_sample.zip` | `verify/run_verify_pcb.ps1`（`PCB_ManufactureData.getGerberFile`） | 当前样本 10267 B；含 GTL/GBL/GTO/GBO/GTS/GBS/GTP/GKO/钻孔/FlyingProbeTesting/下单必读 |
| `bom_sample.csv` | 同上（`getBomFile('bom_sample','csv')`） | 当前样本 494 B，UTF-16LE TSV（不是逗号分隔）；含 C14663×1、C25804×2 |
| `pick_place_sample.csv` | 同上（`getPickAndPlaceFile('pick_place_sample','csv','mm')`） | 当前样本 1458 B，UTF-16LE TSV 坐标文件，与 BOM 位号一致 |
| `factory_report.json` | `agent/build_factory_report.ps1`（原理图侧样本） | 过 `schemas/factory_report.schema.json` 校验；签核栏仍为 TODO 草稿 |
| `quote_*.png` | 下单页截图 | **尚未产出**：匿名打开下单 URL 被登录页拦截（见 `evidence/pcb_order_page_20261217.png`）；登录后截图需含日期、层数、尺寸、价格，截完关闭，不支付不下单 |

**红线**：任何对外报价一律以官方下单页实时价格为准，仓库里的价格表只是口径参考。
