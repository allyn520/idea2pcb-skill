# 案例 3 · BOM → 原理图 → PCB → 制造文件

**状态：部分实现**（原理图段已验证；PCB 到制造文件已验证；报价页截图因匿名访问触发登录拦截未完成。所有者：员工 C，截止 12/31）

> R-4（2026-12-19）起：本案例属于**可选后续模块**——只有用户明确说「继续」才触发；用户没说要，就不提、不跑。两个入口脚本都带 `-UserSaidContinue` 触发闸（不带则退出码 3 跳过，不启动 EDA）；JS 脚本头部也有守卫，不能直接 `lceda-pro invoke`。

## 已验证部分（原理图）

脚本：[verify/run_verify.js](../../verify/run_verify.js)
原始输出：[verify/verify_result.json](../../verify/verify_result.json)

| 指标 | 值 |
|---|---|
| 步骤 | 22 步全过 |
| 耗时 | 约 4~13 秒（随机器与新建工程波动，以 `verify/verify_result.json` 的 `totalMs` 为准） |
| 悬空引脚 | 6 → 2 → 0 |
| 违规对象 | 7 → 3 → 1 |
| 残留告警 | 1 条 `ATTRMATCHCODE`（平台数据问题） |

## 已验证部分（PCB → 制造文件，2026-12-17）

脚本：[verify/run_verify_pcb.js](../../verify/run_verify_pcb.js) + 包装 [verify/run_verify_pcb.ps1](../../verify/run_verify_pcb.ps1)（入口命令：`pwsh -NoProfile -File .\verify\run_verify_pcb.ps1 -UserSaidContinue`）
原始输出：[verify/verify_pcb_result.json](../../verify/verify_pcb_result.json)（`verdict=PASS`，`totalMs=35863`）

| 指标 | 值 |
|---|---|
| 建板 / 绑定 Board / 激活 / 导入变更 | 全过；导入 3 器件 `C1/R1/R2`，`netlistLength=6240` |
| 布局 / 摆件 / 板框 | `autoLayout` completed；250 间距水平摆件；板框 800×300（器件外包 ±150） |
| 自动布线 | 极速引擎 `ULTRA_FAST` + `engineConfig`（SIG/GND，10 mil）completed |
| PCB DRC | `check(true,false,false)=true`；详细模式顶层 0 类 |
| 制造文件 | `output/gerber_sample.zip` 10267 B、`output/bom_sample.csv` 494 B、`output/pick_place_sample.csv` 1458 B |
| 下单 URL | PCB 与 SMT URL 已生成；`paid=false, ordered=false` |

## 未完成部分

- 报价页截图：匿名打开 PCB 下单 URL 被登录页拦截（见 `evidence/pcb_order_page_20261217.png`），SMT URL 落到 BOM 上传首页（`evidence/smt_bom_page_20261217.png`）；需登录账号后打开 `verify/verify_pcb_result.json` 的 `order.pcb.url` 补截图到 `output/quote_*.png`，截完关闭，不支付、不下单。
- 真实上传 `gerber_sample.zip` / `bom_sample.csv` 的可上传性验证。
- 出厂报告与 PCB 制造文件的合并仍待接（当前 `output/factory_report.json` 为原理图侧样本）。

## 运行（原理图段，用户说「继续」之后）

```powershell
# 仓库根目录；包装脚本会自动开无头会话、注入「用户已说继续」标记并写 verify/verify_result.json
pwsh -NoProfile -File .\verify\run_verify.ps1 -UserSaidContinue
```

## 运行（PCB → 制造文件段，用户说「继续」之后）

```powershell
# 仓库根目录
pwsh -NoProfile -File .\verify\run_verify_pcb.ps1 -UserSaidContinue
```

## 验收口径

见 `docs/acceptance.md` F1 ~ F9。
