/**
 * Idea2PCB PCB 链路验证（C-04）
 *
 * 目标：建板 → 导入原理图变更 → PCB_Drc.check → 导出 Gerber / BOM / 坐标文件 → 生成下单页 URL。
 * 红线：不支付、不下单、不打开浏览器、不采购；只产出制造文件与下单页 URL 供人工核价截图。
 *
 * 说明：lceda-pro invoke 的 JS 环境没有 process/require/fs，SYS_FileSystem.saveFile 在 CLI 下会弹保存框；
 *       因此本脚本把 File 读成 base64 放进返回值，由 verify/run_verify_pcb.ps1 解码写盘到 output/。
 *
 * 运行（推荐用 PowerShell 包装脚本；仅用户说「继续」后触发）：
 *   pwsh -NoProfile -File verify/run_verify_pcb.ps1 -UserSaidContinue
 *
 * R-4 闸门降级（2026-12-19）：本脚本属于「可选后续模块」——只有用户明确说「继续」才触发。
 *       不要直接 lceda-pro invoke 本文件：包装脚本会在原文前注入「用户已说继续」标记，否则下面第一段报错退出。
 */
if (typeof __IDEA2PCB_USER_SAID_CONTINUE__ === 'undefined' || __IDEA2PCB_USER_SAID_CONTINUE__ !== true) {
	throw new Error('可选后续模块：只有用户明确说「继续」才触发（请用 verify/run_verify_pcb.ps1 -UserSaidContinue）。');
}
const t0 = Date.now();
const SYS_LIB = '0819f05c4eef4c71ace90d822a990e87';
const PART_R = 'C25804';
const PART_C = 'C14663';

const report = { verdict: 'FAIL', scope: 'pcb_to_manufacturing_files', steps: [], gates: {}, bom: [], drc: [], selfHeal: {}, files: {}, order: {} };
const sleep = (ms) => new Promise((r) => eda.sys_Timer.setTimeoutTimer('w' + Math.random().toString(36).slice(2), ms, r));
function mark(name, ok, detail) { report.steps.push({ name, ok, detail }); }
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
const safe = (v) => { try { return JSON.parse(JSON.stringify(v)); } catch (e) { return String(v); } };

async function fileToB64(file) {
	if (!file) return null;
	const buf = await file.arrayBuffer();
	const bytes = new Uint8Array(buf);
	let bin = '';
	const chunk = 0x8000;
	for (let i = 0; i < bytes.length; i += chunk) {
		bin += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
	}
	return { name: file.name || '', type: file.type || '', size: bytes.length, base64: btoa(bin) };
}

// ── 选型样例 + 新建唯一工程 + 原理图（沿用 run_verify.js 已验证流程） ──
const picked = {};
for (const part of [PART_R, PART_C]) {
	const item = await run('select_' + part, async () => {
		const list = await eda.lib_Device.searchByProperties({ supplierId: part }, undefined, undefined, undefined, 1, 1);
		const d = list && list[0];
		if (!d) throw new Error('未命中 ' + part);
		const p = d.otherProperty || {};
		return { name: d.name, supplierPart: p['Supplier Part'] || part, partClass: p['JLCPCB Part Class'] || '', footprint: p['Supplier Footprint'] || '', intoBom: p['Add into BOM'] || '' };
	});
	if (item) picked[part] = item;
}
report.bom = Object.values(picked).map((v, i) => ({ ref: i === 0 ? 'R' : 'C', ...v }));
report.gates.selection = { ok: report.bom.length === 2 && report.bom.every((b) => b.intoBom === 'yes' && b.supplierPart), items: report.bom.length };

const created = await run('createIsolatedProject', async () => {
	const prev = await eda.dmt_Project.getCurrentProjectInfo().catch(() => null);
	const stamp = new Date().toISOString().replace(/[-:TZ.]/g, '').slice(0, 14);
	const requestedName = 'Idea2PCB_PCB验证_' + stamp + '_' + Math.random().toString(36).slice(2, 6);
	const uuid = await eda.dmt_Project.createProject(requestedName, undefined, undefined, undefined, 'Idea2PCB PCB 链路到制造文件验证（新建唯一工程）');
	if (!uuid) throw new Error('createProject 未返回工程 UUID');
	for (let i = 0; i < 5; i++) {
		const opened = await eda.dmt_Project.openProject(uuid).catch(() => false);
		await eda.dmt_Project.waitForReady().catch(() => false);
		const now = await eda.dmt_Project.getCurrentProjectInfo().catch(() => null);
		if (now && now.uuid === uuid) {
			return { requestedName, uuid, openProjectReturned: opened, attempts: i + 1, previouslyOpen: prev && prev.uuid ? { uuid: prev.uuid, friendlyName: prev.friendlyName } : null };
		}
		await sleep(800);
	}
	const actual = await eda.dmt_Project.getCurrentProjectInfo().catch(() => null);
	throw new Error('新建的工程未能成为当前工程：期望 ' + uuid + '，实际 ' + (actual && actual.uuid));
});
const verified = await run('verifyProjectUuid', async () => {
	if (!created) throw new Error('无新建工程可校验');
	const cur = await eda.dmt_Project.getCurrentProjectInfo().catch(() => null);
	if (!cur || cur.uuid !== created.uuid) throw new Error('UUID 回读不一致');
	return { uuid: cur.uuid, friendlyName: cur.friendlyName, matched: true };
});
if (!created || !verified) {
	report.fatal = '唯一工程创建或 UUID 回读失败，已中止';
	report.totalMs = Date.now() - t0;
	return report;
}
report.project = { mode: 'created', uuid: verified.uuid, friendlyName: verified.friendlyName, requestedName: created.requestedName, uuidReadbackMatched: true, openProjectReturned: created.openProjectReturned, attempts: created.attempts, previouslyOpen: created.previouslyOpen };

const schUuid = await run('createSchematic', () => eda.dmt_Schematic.createSchematic());
await run('waitProjectReady', () => eda.dmt_Project.waitForReady());
const schInfo = await run('getSchematicInfo', async () => {
	const i = await eda.dmt_Schematic.getSchematicInfo(schUuid);
	return { name: i.name, page: i.page && i.page[0] && { name: i.page[0].name, uuid: i.page[0].uuid } };
});
if (!schInfo || !schInfo.page) { report.fatal = '图页创建失败'; report.totalMs = Date.now() - t0; return report; }
const ctx = { projectId: report.project.uuid, schematicName: schInfo.name, pageName: schInfo.page.name };
await run('openSchematicDocument', async () => {
	const tabId = await eda.dmt_EditorControl.openDocument(schInfo.page.uuid);
	const ready = tabId ? await eda.dmt_EditorControl.waitForDocumentReady(tabId) : false;
	await eda.sch_Document.waitForAllDocsConsistent({ timeoutMs: 30000 }).catch(() => null);
	return { tabId, ready };
});

const placed = {};
for (const [designator, x, y, part] of [['R1', 100, 100, picked[PART_R]], ['R2', 100, 160, picked[PART_R]], ['C1', 200, 100, picked[PART_C]]]) {
	await run('place_' + designator, () => eda.sch_SourcePrimitiveComponent.add({ ...ctx, libraryUuid: SYS_LIB, name: part.name, x, y, designator }));
	const comp = unwrap(await run('read_' + designator, () => eda.sch_SourcePrimitiveComponent.get({ ...ctx, designator })));
	if (comp) placed[designator] = { primitiveId: comp.primitiveId, pins: comp.pins || [] };
}
const drcOf = async () => {
	const list = await eda.sch_Drc.check(true, false, true);
	const items = (list || []).map((v) => ({ type: v && v.type, rule: v && v.rule, targets: (v && v.primitives ? v.primitives : []).map((p) => p.designator || p.name || p.primitiveId) }));
	return { count: items.length, targetsTotal: items.reduce((n, i) => n + i.targets.length, 0), floatingPins: items.filter((i) => i.rule === 'CHECKFLOATPIN').reduce((n, i) => n + i.targets.length, 0), rules: items.map((i) => i.rule), items };
};
const stage0 = await run('sch_drc_stage0', drcOf);
const pinOf = (d, n) => { const c = placed[d]; if (!c) return null; const p = c.pins.find((x) => String(x.pinNumber) === String(n)); return p ? { x: p.x, y: p.y } : null; };
async function wire(from, to, net) {
	for (let i = 0; i < 3; i++) {
		try { const w = await eda.sch_PrimitiveWire.create([from.x, from.y, to.x, to.y], net); if (w) return { net, ok: true, attempt: i + 1 }; } catch (e) {}
		await sleep(400);
	}
	return { net, ok: false };
}
const wires = [];
for (const [a, ap, b, bp, net] of [['R1', 2, 'R2', 2, 'SIG'], ['R1', 1, 'R2', 1, 'GND']]) {
	const pa = pinOf(a, ap), pb = pinOf(b, bp);
	wires.push(pa && pb ? await wire(pa, pb, net) : { net, ok: false, reason: '引脚缺失' });
}
report.gates.design = { ok: wires.length === 2 && wires.every((w) => w.ok), components: Object.keys(placed).length, wires };
await run('sch_consistent', () => eda.sch_Document.waitForAllDocsConsistent({ timeoutMs: 30000 }));
const heal = await run('selfHeal_noConnect', async () => {
	const c = placed.C1; if (!c) return [];
	const done = [];
	for (const p of c.pins) { const r = await eda.sch_SourcePin.setNoConnect({ ...ctx, primitiveId: c.primitiveId, pinId: p.pinId, noConnect: true }); done.push({ pin: p.pinNumber, ok: !!(r && r.ok) }); }
	return done;
});
await run('sch_consistent_after', () => eda.sch_Document.waitForAllDocsConsistent({ timeoutMs: 30000 }));
const stage2 = await run('sch_drc_stage2', drcOf);
report.selfHeal = { applied: Array.isArray(heal) ? heal.filter((h) => h.ok).length : 0, floatingPinCounts: [stage0, stage2].filter(Boolean).map((s) => s.floatingPins), targetCounts: [stage0, stage2].filter(Boolean).map((s) => s.targetsTotal) };
report.gates.schematic = { ok: !!(stage0 && stage2 && stage2.floatingPins === 0 && stage2.targetsTotal < stage0.targetsTotal && wires.every((w) => w.ok)), stage0, stage2 };

// ── PCB 链路（C-04） ────────────────────────────────────────────
const pcbCreated = await run('createPcb', async () => {
	if (typeof eda.dmt_Pcb?.createPcb !== 'function') throw new Error('缺少 DMT_Pcb.createPcb');
	const pcbUuid = await eda.dmt_Pcb.createPcb();
	if (!pcbUuid) throw new Error('createPcb 未返回 PCB UUID');
	await eda.dmt_Project.waitForReady();
	const info = await eda.dmt_Pcb.getPcbInfo(pcbUuid);
	return { pcbUuid, name: info && info.name, parentBoardName: info && info.parentBoardName, parentProjectUuid: info && info.parentProjectUuid };
});

const boardLink = await run('linkSchematicAndPcbToBoard', async () => {
	if (!pcbCreated) throw new Error('无 PCB 可关联');
	if (typeof eda.dmt_Board?.createBoard !== 'function') throw new Error('缺少 DMT_Board.createBoard');
	const boardName = await eda.dmt_Board.createBoard(schUuid, pcbCreated.pcbUuid);
	if (!boardName) throw new Error('createBoard 返回 undefined（schematicUuid 需为原理图实体 UUID）');
	await eda.dmt_Project.waitForReady();
	const info = await eda.dmt_Board.getBoardInfo(boardName);
	return {
		boardName,
		schematicUuid: info && info.schematic && info.schematic.uuid,
		pcbUuid: info && info.pcb && info.pcb.uuid,
	};
});

const pcbOpened = await run('openAndActivatePcb', async () => {
	if (!pcbCreated) throw new Error('无 PCB 可打开');
	const tabId = await eda.dmt_EditorControl.openDocument(pcbCreated.pcbUuid);
	const ready = tabId ? await eda.dmt_EditorControl.waitForDocumentReady(tabId) : false;
	const active = tabId ? await eda.dmt_EditorControl.activateDocument(tabId) : false;
	if (!tabId || !ready || !active) throw new Error('PCB 文档未就绪或无法激活：tab=' + tabId + ' ready=' + ready + ' active=' + active);
	return { tabId, ready, active };
});

const imported = await run('importChanges', async () => {
	if (!pcbOpened) throw new Error('PCB 未激活');
	if (typeof eda.pcb_Document?.importChanges !== 'function') throw new Error('缺少 PCB_Document.importChanges');
	const ok = await eda.pcb_Document.importChanges(schUuid, true);
	if (!ok) throw new Error('importChanges 返回 false');
	let designators = [];
	let ids = [];
	for (let i = 0; i < 4; i++) {
		await sleep(800);
		ids = (await eda.pcb_PrimitiveComponent.getAllPrimitiveId()) || [];
		const comps = ids.length ? await eda.pcb_PrimitiveComponent.get(ids) : [];
		const list = (Array.isArray(comps) ? comps : [comps]).filter(Boolean);
		designators = list.map((c) => (typeof c.getState_Designator === 'function' ? c.getState_Designator() : c.designator || '')).filter(Boolean);
		if (designators.length >= 3) break;
	}
	const netlist = await eda.pcb_Net.getNetlist().catch(() => '');
	return { ok: true, primitiveIds: ids, designators: designators.sort(), components: designators.length, netlistLength: (netlist || '').length, netlistExcerpt: (netlist || '').slice(0, 400) };
});
report.gates.pcbImport = { ok: !!(imported && imported.components >= 3 && ['C1', 'R1', 'R2'].every((d) => imported.designators.includes(d))), detail: imported };

const autoLayout = await run('autoLayout', async () => {
	if (typeof eda.pcb_Document?.startAutoLayout !== 'function') throw new Error('缺少 PCB_Document.startAutoLayout');
	const job = await eda.pcb_Document.startAutoLayout();
	const jobId = job && job.jobId;
	if (!jobId) throw new Error('startAutoLayout 未返回 jobId');
	let status = null;
	for (let i = 0; i < 30; i++) {
		await sleep(1000);
		status = await eda.pcb_Document.getAutoJobStatus(jobId);
		if (!status || status.state === 'completed' || status.state === 'failed' || status.state === 'canceled') break;
	}
	if (!status || status.state !== 'completed') {
		await eda.pcb_Document.cancelAutoJob(jobId).catch(() => false);
		throw new Error('autoLayout 未完成：' + JSON.stringify(status));
	}
	return { jobId, state: status.state, progress: status.progress };
});
report.gates.pcbLayout = { ok: !!(autoLayout && autoLayout.state === 'completed'), detail: autoLayout };

const placeComponents = await run('placeComponents', async () => {
	const ids = await eda.pcb_PrimitiveComponent.getAllPrimitiveId();
	const comps = await eda.pcb_PrimitiveComponent.get(ids);
	const sorted = (comps || []).slice().sort((a, b) => String(a.getState_Designator()).localeCompare(String(b.getState_Designator())));
	if (sorted.length === 0) throw new Error('PCB 无器件可摆放');
	const placedPos = [];
	for (let i = 0; i < sorted.length; i++) {
		const c = sorted[i];
		const x = i * 250;
		const y = -300;
		await eda.pcb_PrimitiveComponent.modify(c.getState_PrimitiveId(), { x, y, rotation: 0 });
		placedPos.push({ designator: c.getState_Designator(), x, y, rotation: 0 });
	}
	await sleep(500);
	const after = await eda.pcb_PrimitiveComponent.get(ids);
	const readback = (after || []).map((c) => ({ designator: c.getState_Designator(), x: c.getState_X(), y: c.getState_Y() }));
	return { spacing: 250, placedPos, readback };
});
report.gates.pcbPlacement = { ok: !!placeComponents, detail: placeComponents };

const boardOutline = await run('createBoardOutline', async () => {
	const ids = await eda.pcb_PrimitiveComponent.getAllPrimitiveId();
	const comps = await eda.pcb_PrimitiveComponent.get(ids);
	if (!comps || comps.length === 0) throw new Error('无器件，无法计算板框范围');
	const xs = comps.map((c) => c.getState_X());
	const ys = comps.map((c) => c.getState_Y());
	const margin = 150; // 给器件焊盘/丝印与板边留足间距，避免板框压焊盘或布线贴边
	const minX = Math.min(...xs) - margin;
	const maxX = Math.max(...xs) + margin;
	const minY = Math.min(...ys) - margin;
	const maxY = Math.max(...ys) + margin;
	// 注意：MathPolygon 的 R 以左上角为锚点，板坐标 Y 向上为正，因此锚点 y 取 maxY
	const rect = eda.pcb_MathPolygon.createPolygon(['R', minX, maxY, maxX - minX, maxY - minY, 0, 0]);
	const outline = await eda.pcb_PrimitivePolyline.create('', 11, rect, 10, false);
	return { primitiveId: outline.getState_PrimitiveId(), layer: 11, bounds: { minX, minY, maxX, maxY }, source: rect.getSource() };
});
report.gates.pcbOutline = { ok: !!boardOutline, detail: boardOutline };

const autoRoute = await run('autoRoute', async () => {
	if (!imported) throw new Error('PCB 尚未导入器件');
	if (typeof eda.pcb_Document?.startAutoRouting !== 'function') throw new Error('缺少 PCB_Document.startAutoRouting');
	// 重新确认 PCB 仍处于激活态（importChanges / autoLayout 后焦点可能变化）
	if (pcbOpened && pcbOpened.tabId) await eda.dmt_EditorControl.activateDocument(pcbOpened.tabId).catch(() => false);
	await sleep(500);
	const attempts = [];
	try {
		const layers = await eda.pcb_Layer.getAllLayers();
		const signalLayers = (layers || []).filter((l) => l.type === 'SIGNAL' && l.layerStatus === 1).map((l, i) => ({ id: l.id, dir: i % 2 === 0 ? 'V' : 'H' }));
		const ids = await eda.pcb_PrimitiveComponent.getAllPrimitiveId();
		const comps = await eda.pcb_PrimitiveComponent.get(ids);
		const netNames = Array.from(new Set((comps || []).flatMap((c) => (c.getState_Pads() || []).map((p) => p.net)).filter(Boolean)));
		if (signalLayers.length > 0 && netNames.length > 0) {
			attempts.push({ label: 'ultra-fast', props: { optimization: 2, engineConfig: { layers: signalLayers, classes: [{ name: 'ALL', nets: netNames, width: 10 }] } } });
		}
	} catch (e) { /* 图层枚举失败时只保留常规引擎尝试 */ }
	attempts.push({ label: 'regular-default', props: {} }, { label: 'regular-completion', props: { optimization: 1 } });
	const errors = [];
	for (const a of attempts) {
		try {
			const job = await eda.pcb_Document.startAutoRouting(a.props);
			const jobId = job && job.jobId;
			if (!jobId) throw new Error('startAutoRouting 未返回 jobId');
			let status = null;
			for (let i = 0; i < 45; i++) {
				await sleep(2000);
				status = await eda.pcb_Document.getAutoJobStatus(jobId);
				if (!status || status.state === 'completed' || status.state === 'failed' || status.state === 'canceled') break;
			}
			if (status && status.state === 'completed') {
				return { jobId, state: status.state, progress: status.progress, mode: a.label };
			}
			await eda.pcb_Document.cancelAutoJob(jobId).catch(() => false);
			errors.push(a.label + ': ' + JSON.stringify(status));
		} catch (e) {
			errors.push(a.label + ': ' + String((e && e.message) || e));
		}
	}
	throw new Error('自动布线失败：' + errors.join(' | '));
});
report.gates.pcbRoute = { ok: !!(autoRoute && autoRoute.state === 'completed'), detail: autoRoute };

const pcbDrc = await run('pcbDrcCheck', async () => {
	if (typeof eda.pcb_Drc?.check !== 'function') throw new Error('缺少 PCB_Drc.check');
	const detailed = await eda.pcb_Drc.check(true, false, true);
	const boolGate = await eda.pcb_Drc.check(true, false, false);
	const arr = Array.isArray(detailed) ? detailed : [];
	return { boolGate: boolGate === true, detailTopLength: arr.length, details: safe(detailed) };
});
report.drc = [{ stage: 'PCB_Drc 详细模式', detail: pcbDrc }];
report.gates.pcbDrc = { ok: !!(pcbDrc && pcbDrc.detailTopLength === 0), boolGate: pcbDrc ? pcbDrc.boolGate : null, detailTopLength: pcbDrc ? pcbDrc.detailTopLength : null, note: '详细模式顶层数组长度=错误类别数；为 0 表示 DRC 全绿（不代表电路正确）' };

const exported = await run('exportManufacturingFiles', async () => {
	if (typeof eda.pcb_ManufactureData?.getGerberFile !== 'function') throw new Error('缺少 PCB_ManufactureData.getGerberFile');
	const gerber = await eda.pcb_ManufactureData.getGerberFile('gerber_sample');
	if (!gerber) throw new Error('getGerberFile 返回 undefined');
	const bom = await eda.pcb_ManufactureData.getBomFile('bom_sample', 'csv');
	if (!bom) throw new Error('getBomFile 返回 undefined');
	const pnp = await eda.pcb_ManufactureData.getPickAndPlaceFile('pick_place_sample', 'csv', 'mm');
	if (!pnp) throw new Error('getPickAndPlaceFile 返回 undefined');
	const g = await fileToB64(gerber);
	const b = await fileToB64(bom);
	const p = await fileToB64(pnp);
	report.files = {
		gerber_sample: { target: 'gerber_sample.zip', name: g.name, type: g.type, size: g.size, base64: g.base64 },
		bom_sample: { target: 'bom_sample.csv', name: b.name, type: b.type, size: b.size, base64: b.base64 },
		pick_place_sample: { target: 'pick_place_sample.csv', name: p.name, type: p.type, size: p.size, base64: p.base64 },
	};
	return {
		files: [
			{ key: 'gerber_sample', target: 'gerber_sample.zip', name: g.name, type: g.type, size: g.size },
			{ key: 'bom_sample', target: 'bom_sample.csv', name: b.name, type: b.type, size: b.size },
			{ key: 'pick_place_sample', target: 'pick_place_sample.csv', name: p.name, type: p.type, size: p.size },
		],
	};
});
report.gates.export = { ok: !!(exported && exported.files.every((f) => f.size > 0)), files: exported ? exported.files : [] };

const order = await run('getOrderUrls', async () => {
	const pcbUrl = typeof eda.pcb_ManufactureData?.getPcbOrderUrl === 'function' ? await eda.pcb_ManufactureData.getPcbOrderUrl().catch((e) => ({ error: String((e && e.message) || e) })) : { error: '缺少 getPcbOrderUrl' };
	const smtUrl = typeof eda.pcb_ManufactureData?.getSmtComponentsOrderUrl === 'function' ? await eda.pcb_ManufactureData.getSmtComponentsOrderUrl().catch((e) => ({ error: String((e && e.message) || e) })) : { error: '缺少 getSmtComponentsOrderUrl' };
	const norm = (v) => (typeof v === 'string' ? { url: v } : v || {});
	report.order = { pcb: norm(pcbUrl), smt: norm(smtUrl), paid: false, ordered: false, note: '仅生成下单页 URL，不支付、不下单；截图由人工完成' };
	return report.order;
});
report.gates.order = { ok: !!(order && order.pcb && typeof order.pcb.url === 'string' && order.pcb.url.length > 0), pcbUrl: order && order.pcb && order.pcb.url, smtUrl: order && order.smt && order.smt.url };

const requiredSteps = ['createPcb', 'linkSchematicAndPcbToBoard', 'openAndActivatePcb', 'importChanges', 'autoLayout', 'placeComponents', 'createBoardOutline', 'autoRoute', 'pcbDrcCheck', 'exportManufacturingFiles'];
const requiredOk = requiredSteps.every((n) => (report.steps.find((s) => s.name === n) || {}).ok === true);
report.verdict = requiredOk && report.gates.selection.ok && report.gates.schematic.ok && report.gates.pcbImport.ok && report.gates.export.ok && report.gates.pcbDrc.ok ? 'PASS' : 'FAIL';
report.totalMs = Date.now() - t0;
return report;