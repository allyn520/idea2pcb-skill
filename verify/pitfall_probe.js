/**
 * 已知陷阱探针（C-02）：实测 docs/known_pitfalls.md #7 / #8 / #10 在本机客户端（V4.1.128）的当前表现。
 * 只读探测，不创建/修改任何工程。
 * R-4 闸门降级（2026-12-19）：本探针属于「可选后续模块」——只有用户明确说「继续」才触发；用户没说继续，就不提、不跑。
 *   结果为 2026-12-16 的一次性只读探测（已归档 verify/pitfall_probe_20261216.json）；
 *   如需重跑：先确认用户说「继续」，再在临时副本首行注入 `const __IDEA2PCB_USER_SAID_CONTINUE__ = true;` 后交给 lceda-pro invoke。
 */
if (typeof __IDEA2PCB_USER_SAID_CONTINUE__ === 'undefined' || __IDEA2PCB_USER_SAID_CONTINUE__ !== true) {
	throw new Error('可选后续模块：只有用户明确说「继续」才触发（重跑前先确认用户说继续并注入 __IDEA2PCB_USER_SAID_CONTINUE__ = true）。');
}
const out = { at: new Date().toISOString(), client: 'V4.1.128', probes: {} };
const safe = (x) => {
	try {
		return JSON.parse(JSON.stringify(x));
	} catch (e) {
		return String(x);
	}
};
const errOf = (e) => ({ message: String((e && e.message) || e), code: e && e.code });

try {
	const r = await eda.lib_Device.batchSearchDevices({ queries: [{ wd: '10k 0603', limit: 5 }] });
	const s = safe(r);
	out.probes.batchSearchDevices = {
		ok: true,
		type: Array.isArray(s) ? 'array' : typeof s,
		length: Array.isArray(s) ? s.length : null,
		keys: s && typeof s === 'object' ? Object.keys(s).slice(0, 20) : null,
		preview: Array.isArray(s) ? s.slice(0, 2) : s,
	};
} catch (e) {
	out.probes.batchSearchDevices = { ok: false, error: errOf(e) };
}

try {
	const r = await eda.dmt_Project.getAllProjectsUuid();
	const s = safe(r);
	out.probes.getAllProjectsUuid = {
		ok: true,
		type: Array.isArray(s) ? 'array' : typeof s,
		count: Array.isArray(s) ? s.length : null,
		value: Array.isArray(s) ? s.slice(0, 20) : s,
	};
} catch (e) {
	out.probes.getAllProjectsUuid = { ok: false, error: errOf(e) };
}

return out;