/**
 * 已知陷阱探针（C-02）：实测 docs/known_pitfalls.md #7 / #8 / #10 在本机客户端（V4.1.128）的当前表现。
 * 只读探测，不创建/修改任何工程。
 * 运行：lceda-pro invoke --session <SESSION_ID> --code-file ".\verify\pitfall_probe.js" --timeout 120000 |
 *       Set-Content -Encoding UTF8 ".\verify\pitfall_probe_20261216.json"
 */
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