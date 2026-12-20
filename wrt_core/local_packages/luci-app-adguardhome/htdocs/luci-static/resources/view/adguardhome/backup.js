'use strict';
'require form';
'require view';
'require uci';
'require fs';
'require ui';

'require tools.adguardhome as agh';

return view.extend({
    load: function () {
        return uci.load('AdGuardHome').then(function () {
            const workdir = uci.get('AdGuardHome', 'AdGuardHome', 'workdir') || '/usr/bin/AdGuardHome';
            return Promise.all([
                agh.status(),
                L.resolveDefault(agh.importPreview(), ''),
                L.resolveDefault(fs.list(workdir + '/data'), [])
            ]);
        });
    },

    render: function (data) {
        const status = data[0] || {};
        const importPreview = (data[1] || '').trim();
        const workdirFiles = data[2] || [];

        let m, s, o;

        m = new form.Map('AdGuardHome');
        s = m.section(form.NamedSection, 'AdGuardHome', 'AdGuardHome', _('Backup'));
        s.anonymous = true;

        o = s.option(form.Flag, 'autohost', _('Auto update ipv6 hosts and restart AdGuardHome'),
            _('Scheduled maintenance tasks'));
        o.default = '0';
        o.rmempty = false;
        o.load = function (section_id) {
            const stored = uci.get('AdGuardHome', section_id, 'autohost');
            if (stored !== null && stored !== undefined) return stored;
            const legacy = uci.get('AdGuardHome', section_id, 'crontab');
            const list = Array.isArray(legacy) ? legacy : String(legacy || '').split(/\s+/);
            return list.indexOf('autohost') >= 0 ? '1' : '0';
        };
        o.write = function (section_id, formvalue) {
            uci.set('AdGuardHome', section_id, 'autohost', formvalue);
            uci.unset('AdGuardHome', section_id, 'crontab');
            return true;
        };

        o = s.option(form.DynamicList, 'upprotect', _('Keep files when system upgrade'));
        o.value('$binpath', _('core executable'));
        o.value('$configpath', _('config file'));
        o.value('$logfile', _('log file'));
        o.value('$workdir/data/filters', 'filters');
        o.value('$workdir/data/stats.db', 'stats.db');
        o.value('$workdir/data/querylog.json', 'querylog.json');
        o.value('$workdir/data/sessions.db', 'sessions.db');
        o.rmempty = false;

        o = s.option(form.MultiValue, 'backupfile', _('Backup workdir files when shutdown'),
            _('Will be restore when workdir/data is empty'));
        o.widget = 'checkbox';
        o.rmempty = false;
        ['filters', 'stats.db', 'querylog.json', 'sessions.db'].forEach(function (name) {
            o.value(name, name);
        });
        workdirFiles.forEach(function (entry) {
            if (entry && entry.name && ['filters', 'stats.db', 'querylog.json', 'sessions.db'].indexOf(entry.name) === -1) {
                o.value(entry.name, entry.name);
            }
        });

        o = s.option(form.Value, 'backupwdpath', _('Backup workdir path'));
        o.default = '/usr/bin/AdGuardHome';
        o.rmempty = false;
        ['filters', 'stats.db', 'querylog.json', 'sessions.db'].forEach(function (name) {
            o.depends('backupfile', name);
        });
        workdirFiles.forEach(function (entry) {
            if (entry && entry.name) o.depends('backupfile', entry.name);
        });

        o = s.option(form.DummyValue, '_import', _('Import configuration'),
            _('Restore a previously exported archive. The YAML is validated with the core before it is installed.'));
        o.cfgvalue = function () {
            const preview = E('pre', {
                id: 'agh_import_preview',
                style: 'max-height:16em;overflow:auto;white-space:pre-wrap'
            }, importPreview || _('Upload an archive above to preview it before importing'));
            const input = E('input', { type: 'file', id: 'agh_import_file', 'accept': '.tar.gz,.tgz' });
            const exportBtn = E('button', {
                class: 'cbi-button cbi-button-action',
                click: function () { window.open(agh.endpoint('export_config'), '_blank'); }
            }, _('Export configuration'));
            const uploadBtn = E('button', { class: 'cbi-button cbi-button-action' }, _('Upload & Preview'));
            uploadBtn.addEventListener('click', function () {
                const file = input.files && input.files[0];
                if (!file) {
                    ui.addNotification(null, E('p', _('Please choose a file first')));
                    return;
                }
                const reader = new FileReader();
                reader.onload = function () {
                    const base64 = String(reader.result).split(',', 2)[1] || '';
                    agh.importUpload(base64).then(function (res) {
                        return agh.importPreview().then(function (text) {
                            preview.textContent = (res && res.output ? res.output + '\n' : '') + (text || '');
                            ui.addNotification(null, E('p', res && res.ok ? _('Archive staged, review the preview and confirm') : _('Import staging failed')));
                        });
                    });
                };
                reader.readAsDataURL(file);
            });
            const confirmBtn = E('button', { class: 'cbi-button cbi-button-apply' }, _('Confirm import'));
            confirmBtn.addEventListener('click', function () {
                agh.importApply().then(function (text) {
                    ui.addNotification(null, E('p', text || _('Import finished')));
                    window.location.reload();
                });
            });
            const cancelBtn = E('button', { class: 'cbi-button cbi-button-reset' }, _('Cancel'));
            cancelBtn.addEventListener('click', function () {
                agh.importCancel().then(function () { window.location.reload(); });
            });
            return E('div', {}, [
                E('div', { style: 'display:flex;gap:.5em;flex-wrap:wrap;align-items:center' }, [exportBtn, input, uploadBtn]),
                preview,
                E('div', { style: 'display:flex;gap:.5em;flex-wrap:wrap' }, [confirmBtn, cancelBtn])
            ]);
        };

        return m.render().then(function (node) {
            return E('div', {}, [E('h2', {}, _('AdGuard Home')), node]);
        });
    }
});
