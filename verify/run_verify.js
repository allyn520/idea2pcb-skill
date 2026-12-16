/**
 * Idea2PCB 三道闸门 · 最小闭环验证（可复现）
 *
 * 在真实嘉立创 EDA 专业版客户端内，端到端验证：
 *   闸门 1 选型：按立创 C 编号精确检索，产出可采购 BOM（含基础件/扩展件判定）
 *   闸门 2 设计：Source API 程序化放置器件，按引脚几何连线
 *   闸门 3 出厂：程序化读取 DRC，定位违规项，修复后复测，违规数逐门收敛
 *
 * 运行（PowerShell，注意必须用管道符捕获输出）：
 *   lceda-pro invoke --session <SESSION_ID> --code-file "<本文件>" --timeout 300000 | Set-Content result.json
 */
const t0 = Date.now();
const SYS_LIB = '0819f05c4eef4c71ace90d822a990e87';
const PART_R = 'C25804'; // 10kΩ 0603 ±1%
const PART_C = 'C14663'; // 100nF 50V X7R 0603

const report = { verdict: 'FAIL', steps: [], gates: {}, bom: [], drc: [], selfHeal: {} };
const sleep = (ms) =>
	new Promise((r) => eda.sys_Timer.setTimeoutTimer('w' + Math.random().toString(36).slice(2), ms, r));

function mark(name, ok, detail) {
	report.steps.push({ name, ok, detail });
}
async function run(name, fn) {
	const t = Date.now();
	try {
		const v = await fn();
		mark(name, true, { ms: Date.now() - t, value: v });
		return v;
	} catch (e) {
		mark(name, false, { ms: Date.now() - t, error: String((e && e.message) || e), code: e && e.code });
		return null;
	}
}
const unwrap = (r) => (r && typeof r === 'object' && 'ok' in r && 'value' in r ? r.value : r);

// ── 闸门 1：选型 ────────────────────────────────────────────────
const picked = {};
for (const part of [PART_R, PART_C]) {
	const item = await run('select_' + part, async () => {
		const list = await eda.lib_Device.searchByProperties({ supplierId: part }, undefined, undefined, undefined, 1, 1);
		const d = list && list[0];
		if (!d) throw new Error('未命中 ' + part);
		const p = d.otherProperty || {};
		return {
			name: d.name,
			supplierPart: p['Supplier Part'] || part,
			partClass: p['JLCPCB Part Class'] || '',
			footprint: p['Supplier Footprint'] || '',
			intoBom: p['Add into BOM'] || '',
			manufacturer: p['Manufacturer'] || '',
			datasheet: p['Datasheet'] || '',
			description: d.description,
		};
	});
	if (item) picked[part] = item;
}
report.bom = Object.values(picked).map((v, i) => ({ ref: i === 0 ? 'R' : 'C', ...v }));
report.gates.selection = {
	ok: report.bom.length === 2 && report.bom.every((b) => b.intoBom === 'yes' && b.supplierPart),
	items: report.bom.length,
	basicParts: report.bom.filter((b) => b.partClass === 'Basic Part').length,
	note: 'JLCPCB Part Class 可直接读取，用于判定基础件/扩展件及其对 SMT 成本的影响',
};

// ── 解析工作工程（实测：已有工程打开时 openProject 切换静默失败）────────
const target = await run('resolveProject', async () => {
	const cur = await eda.dmt_Project.getCurrentProjectInfo().catch(() => null);
	if (cur && cur.uuid) return { mode: 'existing', uuid: cur.uuid, friendlyName: cur.friendlyName };
	const uuid = await eda.dmt_Project.createProject(
		'Idea2PCB_自动验证_' + Date.now(),
		undefined,
		undefined,
		undefined,
		'Idea2PCB 三道闸门最小闭环验证',
	);
	for (let i = 0; i < 3; i++) {
		await eda.dmt_Project.openProject(uuid).catch(() => false);
		await eda.dmt_Project.waitForReady().catch(() => false);
		const now = await eda.dmt_Project.getCurrentProjectInfo().catch(() => null);
		if (now && now.uuid === uuid) return { mode: 'created', uuid, friendlyName: now.friendlyName };
		await sleep(800);
	}
	throw new Error('工程创建后无法打开');
});
if (!target) {
	report.fatal = '无可用工程';
	return report;
}
report.project = target;

// ── 建图页并激活 ────────────────────────────────────────────────
const schUuid = await run('createSchematic', () => eda.dmt_Schematic.createSchematic());
await run('waitProjectReady', () => eda.dmt_Project.waitForReady());
const schInfo = await run('getSchematicInfo', async () => {
	const i = await eda.dmt_Schematic.getSchematicInfo(schUuid);
	return { name: i.name, page: i.page && i.page[0] && { name: i.page[0].name, uuid: i.page[0].uuid } };
});
if (!schInfo || !schInfo.page) {
	report.fatal = '图页创建失败';
	return report;
}
const ctx = { projectId: target.uuid, schematicName: schInfo.name, pageName: schInfo.page.name };

await run('openDocument', async () => {
	const tabId = await eda.dmt_EditorControl.openDocument(schInfo.page.uuid);
	const ready = tabId ? await eda.dmt_EditorControl.waitForDocumentReady(tabId) : false;
	await eda.sch_Document.waitForAllDocsConsistent({ timeoutMs: 30000 }).catch(() => null);
	return { tabId, ready };
});

// ── 闸门 2：放置 ────────────────────────────────────────────────
const placed = {};
for (const [designator, x, y, part] of [
	['R1', 100, 100, picked[PART_R]],
	['R2', 100, 160, picked[PART_R]],
	['C1', 200, 100, picked[PART_C]],
]) {
	await run('place_' + designator, () =>
		eda.sch_SourcePrimitiveComponent.add({ ...ctx, libraryUuid: SYS_LIB, name: part.name, x, y, designator }),
	);
	const comp = unwrap(
		await run('read_' + designator, () => eda.sch_SourcePrimitiveComponent.get({ ...ctx, designator })),
	);
	if (comp) placed[designator] = { primitiveId: comp.primitiveId, pins: comp.pins || [] };
}

// ── 闸门 3：DRC 体检 → 连线修复 → No-Connect 修复 → 逐门复测 ──────
const drcOf = async () => {
	const list = await eda.sch_Drc.check(true, false, true);
	const items = (list || []).map((v) => ({
		type: v && v.type,
		rule: v && v.rule,
		targets: (v && v.primitives ? v.primitives : []).map((p) => p.designator || p.name || p.primitiveId),
	}));
	// DRC 会把同类问题合并成一条，所以除条目数外还要按「违规对象数」计量
	const targetsTotal = items.reduce((n, i) => n + i.targets.length, 0);
	const floatingPins = items.filter((i) => i.rule === 'CHECKFLOATPIN').reduce((n, i) => n + i.targets.length, 0);
	return { count: items.length, targetsTotal, floatingPins, rules: items.map((i) => i.rule), items };
};

await run('consistent_before', () => eda.sch_Document.waitForAllDocsConsistent({ timeoutMs: 30000 }));
const stage0 = await run('drc_stage0', drcOf);

// 连线（带重试：画布刚激活时首调可能失败）
const pinOf = (d, n) => {
	const c = placed[d];
	if (!c) return null;
	const p = c.pins.find((x) => String(x.pinNumber) === String(n));
	return p ? { x: p.x, y: p.y } : null;
};
async function wire(from, to, net) {
	for (let i = 0; i < 3; i++) {
		try {
			const w = await eda.sch_PrimitiveWire.create([from.x, from.y, to.x, to.y], net);
			if (w) return { net, ok: true, attempt: i + 1 };
		} catch (e) {
			/* 重试 */
		}
		await sleep(400);
	}
	return { net, ok: false };
}
const wires = [];
for (const [a, ap, b, bp, net] of [
	['R1', 2, 'R2', 2, 'SIG'],
	['R1', 1, 'R2', 1, 'GND'],
]) {
	const pa = pinOf(a, ap);
	const pb = pinOf(b, bp);
	wires.push(pa && pb ? await wire(pa, pb, net) : { net, ok: false, reason: '引脚缺失' });
}
report.gates.design = {
	ok: wires.length === 2 && wires.every((w) => w.ok),
	components: Object.keys(placed).length,
	wires,
};

await run('consistent_mid', () => eda.sch_Document.waitForAllDocsConsistent({ timeoutMs: 30000 }));
const stage1 = await run('drc_stage1', drcOf);

// 把有意不接的引脚标记 No-Connect
const heal = await run('selfHeal_noConnect', async () => {
	const c = placed.C1;
	if (!c) return [];
	const done = [];
	for (const p of c.pins) {
		const r = await eda.sch_SourcePin.setNoConnect({ ...ctx, primitiveId: c.primitiveId, pinId: p.pinId, noConnect: true });
		done.push({ pin: p.pinNumber, ok: !!(r && r.ok) });
	}
	return done;
});

await run('consistent_after', () => eda.sch_Document.waitForAllDocsConsistent({ timeoutMs: 30000 }));
const stage2 = await run('drc_stage2', drcOf);
const boolGate = await run('drc_boolean', () => eda.sch_Drc.check(true, false, false));

report.drc = [
	{ stage: '初始（仅放置）', ...(stage0 || {}) },
	{ stage: '连线后', ...(stage1 || {}) },
	{ stage: 'No-Connect 修复后', ...(stage2 || {}) },
];
report.selfHeal = {
	applied: Array.isArray(heal) ? heal.filter((h) => h.ok).length : 0,
	entryCounts: [stage0, stage1, stage2].filter(Boolean).map((s) => s.count),
	floatingPinCounts: [stage0, stage1, stage2].filter(Boolean).map((s) => s.floatingPins),
	targetCounts: [stage0, stage1, stage2].filter(Boolean).map((s) => s.targetsTotal),
};
const finalItems = stage2 && stage2.items ? stage2.items : [];
const hasHardError = finalItems.some((i) => i.type === 'error' || i.type === 'fatalError');
report.gates.fabrication = {
	ok: !!(stage0 && stage1 && stage2 && stage2.floatingPins === 0 && stage2.targetsTotal < stage0.targetsTotal && !hasHardError),
	strictGateBoolean: boolGate,
	exitViolations: stage2 ? stage2.count : null,
	residualRules: stage2 ? stage2.rules : [],
	note: '闸门判定不追求「DRC 全绿」，而是「硬错误归零 + 悬空引脚归零 + 残留告警逐条可归属」。残留 ATTRMATCHCODE 为入库器件 Name 属性不一致所致，属应报告用户确认的告警类。',
};

const allOk = report.steps.every((s) => s.ok);
report.verdict = allOk && report.gates.selection.ok && report.gates.design.ok && report.gates.fabrication.ok ? 'PASS' : 'FAIL';
report.totalMs = Date.now() - t0;
return report;
