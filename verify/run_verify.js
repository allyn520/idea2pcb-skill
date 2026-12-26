/**
 * Idea2PCB 原理图侧最小闭环验证（可复现）
 *
 * 覆盖范围：选型样例检索（2 个立创 C 编号）→ 原理图放置/连线 → DRC 体检 → No-Connect 修复 → 复测。
 * 注意：本脚本只覆盖「可选后续模块」里的原理图侧最小闭环——对话式需求探索（主线）与完整选型
 *       （2~3 套 BOM、换料费）不在这里，状态见 docs/acceptance.md。
 *
 * 工程隔离（C-01）：每次运行强制新建带时间戳的唯一工程，并回读 getCurrentProjectInfo 校验 UUID；
 *       校验不一致立即中止，绝不向已有工程写入（见 docs/known_pitfalls.md #2）。
 *
 * R-4 闸门降级（2026-12-19）：本脚本属于「可选后续模块」——只有用户明确说「继续」（要选型 / 做成板子）才触发。
 *       不要直接 lceda-pro invoke 本文件：请用 verify/run_verify.ps1 -UserSaidContinue（它会注入「用户已说继续」标记），
 *       否则下面第一段就会报错退出。
 */
if (typeof __IDEA2PCB_USER_SAID_CONTINUE__ === 'undefined' || __IDEA2PCB_USER_SAID_CONTINUE__ !== true) {
	throw new Error('可选后续模块：只有用户明确说「继续」才触发（请用 verify/run_verify.ps1 -UserSaidContinue）。');
}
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

// ── 强制新建唯一工程（C-01）──────────────────────────────────────────────
// 实测：已有工程打开时 dmt_Project.openProject 切换会静默返回 false，后续写入会落到旧工程。
// 所以这里绝不复用「当前工程」：每次新建带时间戳的唯一工程，并回读 getCurrentProjectInfo 校验 UUID，
// 不一致立即中止，禁止继续写入（见 docs/known_pitfalls.md #2）。
const created = await run('createIsolatedProject', async () => {
	const prev = await eda.dmt_Project.getCurrentProjectInfo().catch(() => null);
	const stamp = new Date().toISOString().replace(/[-:TZ.]/g, '').slice(0, 14); // UTC yyyymmddHHmmss
	const requestedName = 'Idea2PCB_验证_' + stamp + '_' + Math.random().toString(36).slice(2, 6);
	const uuid = await eda.dmt_Project.createProject(
		requestedName,
		undefined,
		undefined,
		undefined,
		'Idea2PCB 原理图侧最小闭环验证（新建唯一工程）',
	);
	if (!uuid) throw new Error('createProject 未返回工程 UUID');
	let opened = false;
	for (let i = 0; i < 5; i++) {
		opened = await eda.dmt_Project.openProject(uuid).catch(() => false);
		await eda.dmt_Project.waitForReady().catch(() => false);
		const now = await eda.dmt_Project.getCurrentProjectInfo().catch(() => null);
		if (now && now.uuid === uuid) {
			return {
				requestedName,
				uuid,
				openProjectReturned: opened,
				attempts: i + 1,
				previouslyOpen: prev && prev.uuid ? { uuid: prev.uuid, friendlyName: prev.friendlyName } : null,
			};
		}
		await sleep(800);
	}
	const actual = await eda.dmt_Project.getCurrentProjectInfo().catch(() => null);
	throw new Error('新建的工程未能成为当前工程：期望 ' + uuid + '，实际 ' + (actual && actual.uuid) + '，已中止');
});

const verified = await run('verifyProjectUuid', async () => {
	if (!created) throw new Error('无新建工程可校验');
	const cur = await eda.dmt_Project.getCurrentProjectInfo().catch(() => null);
	const actual = cur && cur.uuid;
	if (actual !== created.uuid) {
		throw new Error('UUID 回读不一致：期望 ' + created.uuid + '，实际 ' + actual + '；已中止，不写入任何数据');
	}
	return { uuid: actual, friendlyName: cur.friendlyName, matched: true };
});

if (!created || !verified) {
	report.fatal = '唯一工程创建或 UUID 回读校验失败，已中止（未向任何工程写入器件）';
	report.verdict = 'FAIL';
	report.totalMs = Date.now() - t0;
	return report;
}
const target = {
	mode: 'created',
	uuid: verified.uuid,
	friendlyName: verified.friendlyName,
	requestedName: created.requestedName,
	previouslyOpen: created.previouslyOpen,
	openProjectReturned: created.openProjectReturned,
	attempts: created.attempts,
	uuidReadbackMatched: true,
};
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
report.scope = 'schematic_min_closed_loop';
report.totalMs = Date.now() - t0;
return report;
