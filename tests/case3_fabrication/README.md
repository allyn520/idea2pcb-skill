# 案例 3 · BOM → 原理图 → PCB → 制造文件

**状态：部分实现**（原理图段已验证；PCB 段未开始。所有者：员工 C，截止 1/12）

## 已验证部分（原理图）

脚本：[verify/run_verify.js](../../verify/run_verify.js)
原始输出：[verify/verify_result.json](../../verify/verify_result.json)

| 指标 | 值 |
|---|---|
| 步骤 | 21 步全过 |
| 耗时 | 4156 ms |
| 悬空引脚 | 6 → 2 → 0 |
| 违规对象 | 7 → 3 → 1 |
| 残留告警 | 1 条 `ATTRMATCHCODE`（平台数据问题） |

## 待补部分（PCB 侧）

1. 建 PCB → 导入原理图变更
2. 自动布局 + 自动布线（`PCB_Document.startAutoRouting`，BETA，900 秒上限）
3. `PCB_Drc.check`
4. 导出 Gerber / BOM / 坐标文件到 `output/`
5. 下单页截图核价
6. 真实打样并点亮（实物照片）

## 运行（原理图段）

```powershell
lceda-pro open --headless true | Out-String
lceda-pro invoke --session <SESSION_ID> --code-file "<仓库>\verify\run_verify.js" --timeout 300000 |
  Set-Content -Encoding UTF8 "<仓库>\verify\verify_result.json"
```

## 验收口径

见 `docs/acceptance.md` F1 ~ F9。
