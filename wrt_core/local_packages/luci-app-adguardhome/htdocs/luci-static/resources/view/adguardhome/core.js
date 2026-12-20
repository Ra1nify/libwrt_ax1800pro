'use strict';
'require form';
'require view';
'require uci';
'require ui';

'require tools.adguardhome as agh';

return view.extend({
    load: function () {
        return uci.load('AdGuardHome').then(function () {
            return Promise.all([
                agh.status(),
                L.resolveDefault(agh.mirrorStatus(), {}),
                L.resolveDefault(agh.mirrorSpeedResult(), '')
            ]);
        });
    },

    render: function (data) {
        const status = data[0] || {};
        const mirrorInfo = data[1] || {};
        const speedResult = (data[2] || '').trim();

        let m, s, o;

        m = new form.Map('AdGuardHome');
        s = m.section(form.NamedSection, 'AdGuardHome', 'AdGuardHome', _('Core'));
        s.anonymous = true;

function sortMirrors(mirrors, info) {
    const order = {};
    mirrors.forEach(function (host, i) { order[host] = i; });
    return mirrors.slice().sort(function (a, b) {
        const ia = info[a], ib = info[b];
        const oka = ia && ia.status === 'ok' && ia.ms !== '-';
        const okb = ib && ib.status === 'ok' && ib.ms !== '-';
        if (oka && okb && Number(ia.ms) !== Number(ib.ms)) return Number(ia.ms) - Number(ib.ms);
        if (!!oka !== !!okb) return oka ? -1 : 1;
        return order[a] - order[b];
    });
}

function mirrorLabel(host, info) {
    const entry = info ? info[host] : null;
    if (!entry) return host;
    const mark = entry.status === 'ok' ? '✓' : '✗';
    return entry.ms !== '-' ? `${host} (${entry.ms} ms ${mark})` : `${host} (${mark})`;
}

function pollUpdateLog(box) {
    let pos = 0;
    (function next() {
        agh.checkUpdate(pos).then(function (res) {
            if (!res) return;
            if (res.content && box) {
                box.value += res.content;
                box.scrollTop = box.scrollHeight;
            }
            pos = res.pos || pos;
            if (res.status === 'running') {
                setTimeout(next, 1000);
            } else {
                ui.addNotification(null, E('p', res.status === 'failed' ? _('Core update failed, see the log above') : _('Core update finished')));
            }
        });
    })();
}

        o = s.option(form.DummyValue, '_core_update', _('Core update'));
        o.cfgvalue = function () {
            const updateLog = E('textarea', {
                id: 'agh_update_log', readonly: '', rows: 8,
                style: 'width:100%;display:none;font-family:monospace;margin-top:.5em'
            });
            const btn = function (title, cls, onclick) {
                return E('button', { class: 'cbi-button ' + cls, click: onclick }, title);
            };
            const buttons = E('div', { style: 'display:flex;gap:.5em;flex-wrap:wrap' }, [
                btn(_('Update Core'), 'cbi-button-apply', function () {
                    updateLog.style.display = '';
                    return agh.updateCore(false).then(function () { pollUpdateLog(updateLog); });
                }),
                btn(_('Force Update'), 'cbi-button-negative', function () {
                    updateLog.style.display = '';
                    return agh.updateCore(true).then(function () { pollUpdateLog(updateLog); });
                })
            ]);
            return E('div', {}, [buttons, updateLog]);
        };

        o = s.option(form.ListValue, 'arch', _('Executable file architecture'));
        o.value('', _('Auto'));
        o.value('386', 'i386');
        o.value('amd64', 'x86_64');
        o.value('armv5', 'armv5');
        o.value('armv6', 'armv6');
        o.value('armv7', 'armv7');
        o.value('arm64', 'aarch64');
        o.value('mips_softfloat', 'mips');
        o.value('mips64_softfloat', 'mips64');
        o.value('mipsle_softfloat', 'mipsel');
        o.value('mips64le_softfloat', 'mips64el');
        o.value('ppc64le', 'powerpc64');
        o.value('riscv64', 'riscv64');
        o.default = '';
        o.rmempty = true;

        o = s.option(form.ListValue, 'upxflag', _('Use upx to compress executable'),
            _('Reduce executable size, but may have compatibility issues after compression'));
        o.value('', _('None'));
        o.value('-1', _('Compress faster'));
        o.value('-9', _('Compress better'));
        o.value('--best', _('Compress best (slow)'));
        o.value('--brute', _('Try all available compression methods & filters (slower)'));
        o.value('--ultra-brute', _('Try even more compression variants (very slow)'));
        o.default = '';
        o.rmempty = true;

        o = s.option(form.Value, 'update_proxy', _('Proxy for update checks'),
            _('Optional proxy for update checks and downloads, for example http://127.0.0.1:7890. Supports http, https, socks5 and socks5h. Leave empty to disable.'));
        o.placeholder = 'http://127.0.0.1:7890';
        o.rmempty = true;
        o.validate = function (section_id, value) {
            value = (value || '').trim();
            if (value === '') return true;
            return /^(https?|socks5h?):\/\/[^\s"']+$/.test(value) || _('Invalid proxy URL');
        };

        o = s.option(form.ListValue, 'update_mirror', _('GitHub mirror for update checks'),
            _('Used for version checks and downloads. Choose GitHub to connect directly.'));
        o.value('', 'GitHub');
        sortMirrors(agh.mirrors, mirrorInfo).forEach(function (host) {
            o.value(host, mirrorLabel(host, mirrorInfo));
        });
        o.rmempty = true;

        let lastMirrorInfo = mirrorInfo;
        const speedByHost = {};
        if (speedResult) {
            const parts = speedResult.split(/\s+/);
            if (parts.length >= 2) speedByHost[parts[0]] = parts.slice(1).join(' ');
        }

        function fillMirrorTable(info) {
            const tbody = document.getElementById('agh_mirror_tbody');
            if (!tbody) return;
            tbody.textContent = '';
            sortMirrors(agh.mirrors, info || {}).forEach(function (host) {
                const entry = info ? info[host] : null;
                const latency = !entry ? '-' : (entry.ms !== '-' ? entry.ms + ' ms' : '-');
                const check = !entry ? '-' : (entry.status === 'ok' ? '✓' : '✗');
                tbody.appendChild(E('tr', {}, [
                    E('td', {}, host),
                    E('td', {}, latency),
                    E('td', {}, check),
                    E('td', {}, speedByHost[host] || '-')
                ]));
            });
        }

        function pollMirrorTable() {
            let attempts = 0;
            (function next() {
                attempts += 1;
                agh.mirrorStatus().then(function (info) {
                    lastMirrorInfo = info || {};
                    fillMirrorTable(lastMirrorInfo);
                    const count = Object.keys(lastMirrorInfo).length;
                    if (count < agh.mirrors.length && attempts < 15) {
                        setTimeout(next, 3000);
                    }
                });
            })();
        }

        function pollMirrorSpeed() {
            let attempts = 0;
            (function next() {
                attempts += 1;
                agh.mirrorSpeedResult().then(function (text) {
                    const value = (text || '').trim();
                    if (value) {
                        const parts = value.split(/\s+/);
                        if (parts.length >= 2) speedByHost[parts[0]] = parts.slice(1).join(' ');
                        fillMirrorTable(lastMirrorInfo);
                    }
                    if (attempts < 10) setTimeout(next, 3000);
                });
            })();
        }

        o = s.option(form.DummyValue, '_mirror_tests', _('Mirror tests'));
        o.cfgvalue = function () {
            const latencyBtn = E('button', {
                class: 'cbi-button cbi-button-action',
                click: function () {
                    return agh.testMirror().then(function (res) {
                        pollMirrorTable();
                        ui.addNotification(null, E('p', res && res.already ? _('Mirror test already running') : _('Mirror test started')));
                    });
                }
            }, _('Test mirror latency'));
            const speedBtn = E('button', {
                class: 'cbi-button cbi-button-action',
                click: function () {
                    const mirror = m.lookupOption('update_mirror', 'AdGuardHome')[0].formvalue('AdGuardHome') || '';
                    return agh.testMirrorSpeed(mirror).then(function (res) {
                        pollMirrorSpeed();
                        ui.addNotification(null, E('p', res && res.already ? _('Speed test already running') : _('Speed test started')));
                    });
                }
            }, _('Test download speed'));
            const tbody = E('tbody', { id: 'agh_mirror_tbody' });
            const table = E('table', { class: 'table' }, [
                E('thead', {}, E('tr', {}, [
                    E('th', {}, _('Mirror')),
                    E('th', {}, _('Latency')),
                    E('th', {}, _('Proxy check')),
                    E('th', {}, _('Download speed'))
                ])),
                tbody
            ]);
            const details = E('details', {}, [
                E('summary', {}, _('Mirror test results')),
                table
            ]);
            setTimeout(function () { fillMirrorTable(mirrorInfo); }, 0);
            return E('div', {}, [
                E('div', { style: 'display:flex;gap:.5em;flex-wrap:wrap' }, [latencyBtn, speedBtn]),
                details
            ]);
        };

        return m.render().then(function (node) {
            return E('div', {}, [E('h2', {}, _('AdGuard Home')), node]);
        });
    }
});
