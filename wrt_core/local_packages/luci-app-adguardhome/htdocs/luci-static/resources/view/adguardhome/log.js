'use strict';
'require view';
'require uci';
'require ui';
'require tools.adguardhome as agh';

const MAX_LINES = 5000;

function pad2(n) {
    return n < 10 ? '0' + n : String(n);
}

function toLocal(str) {
    return str.trim().split('\n').map(function (v) {
        const dt = new Date(v.substring(0, 19) + ' UTC');
        if (!isNaN(dt.getTime())) {
            return dt.getFullYear() + '/' + pad2(dt.getMonth() + 1) + '/' + pad2(dt.getDate()) +
                ' ' + pad2(dt.getHours()) + ':' + pad2(dt.getMinutes()) + ':' + pad2(dt.getSeconds()) +
                v.substring(19);
        }
        return v;
    });
}

return view.extend({
    load: function () {
        return Promise.all([
            uci.load('AdGuardHome'),
            agh.status()
        ]);
    },

    render: function (data) {
        const status = data[1] || {};
        const timereplace = !!status.timereplace;
        const hasLog = !!status.has_log;

        let logLines = [];
        let logPos = 0;
        let paused = false;
        let reverse = true;
        let useLocal = timereplace;

        const area = E('textarea', {
            id: 'agh_log_area', readonly: '', rows: 32,
            style: 'width:100%;font-family:monospace'
        }, hasLog ? '' : _('Please add log path in config to enable log'));

        const filterInput = E('input', { type: 'text', placeholder: _('Filter'), style: 'width:16em' });
        const pauseBox = E('input', { type: 'checkbox' });
        const reverseBox = E('input', { type: 'checkbox', checked: '' });
        const localBox = E('input', { type: 'checkbox', checked: timereplace ? '' : null });

        function renderLog() {
            let lines = logLines.slice();
            const filter = (filterInput.value || '').toLowerCase();
            if (filter) {
                lines = lines.filter(function (v) { return v.toLowerCase().indexOf(filter) !== -1; });
            }
            if (useLocal) {
                lines = toLocal(lines.join('\n'));
            }
            if (reverse) {
                lines.reverse();
            }
            area.value = lines.join('\n');
            area.scrollTop = reverse ? 0 : area.scrollHeight;
        }

        filterInput.addEventListener('input', renderLog);
        pauseBox.addEventListener('change', function () { paused = pauseBox.checked; });
        reverseBox.addEventListener('change', function () { reverse = reverseBox.checked; renderLog(); });
        localBox.addEventListener('change', function () { useLocal = localBox.checked; renderLog(); });

        const clearBtn = E('input', {
            type: 'button', class: 'cbi-button cbi-button-apply', value: _('Clear log'),
            click: function () {
                agh.clearLog().then(function () {
                    logLines = [];
                    logPos = 0;
                    renderLog();
                });
            }
        });

        const downloadBtn = E('input', {
            type: 'button', class: 'cbi-button cbi-button-apply', value: _('Download log'),
            click: function () {
                const dt = new Date();
                const stamp = (dt.getMonth() + 1) + '-' + dt.getDate() + '-' + dt.getHours() + '_' + dt.getMinutes();
                const blob = new Blob([logLines.join('\n')], { type: 'text/plain' });
                const link = document.createElement('a');
                link.download = 'AdGuardHome' + stamp + '.log';
                link.href = URL.createObjectURL(blob);
                document.body.appendChild(link);
                link.click();
                document.body.removeChild(link);
                URL.revokeObjectURL(link.href);
            }
        });

        function poll() {
            if (paused || !hasLog) {
                setTimeout(poll, 1000);
                return;
            }
            agh.getLog(logPos).then(function (res) {
                if (!res) { setTimeout(poll, 3000); return; }
                if (res.content) {
                    const chunk = res.content.split('\n');
                    if (chunk.length && chunk[chunk.length - 1] === '') chunk.pop();
                    logLines = logLines.concat(chunk);
                    if (logLines.length > MAX_LINES) logLines = logLines.slice(-MAX_LINES);
                    renderLog();
                }
                if (res.pos !== undefined && res.pos !== null) {
                    logPos = parseInt(res.pos, 10) || logPos;
                }
                setTimeout(poll, 3000);
            });
        }
        if (hasLog) poll();

        return E('div', {}, [
            E('h2', {}, _('Log')),
            E('div', {}, [
                E('label', {}, [reverseBox, ' ', _('Reverse')]),
                timereplace ? E('span', {}, [' ', E('label', {}, [localBox, ' ', _('Use localtime')])]) : '',
                ' ',
                E('label', {}, [pauseBox, ' ', _('Pause')]),
                ' ',
                filterInput
            ]),
            area,
            E('div', {}, [clearBtn, ' ', downloadBtn])
        ]);
    },

    handleSave: null,
    handleSaveApply: null,
    handleReset: null
});
