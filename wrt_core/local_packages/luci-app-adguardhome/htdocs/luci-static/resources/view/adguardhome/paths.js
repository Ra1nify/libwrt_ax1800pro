'use strict';
'require form';
'require view';
'require uci';

'require tools.adguardhome as agh';

return view.extend({
    load: function () {
        return uci.load('AdGuardHome').then(function () {
            return Promise.all([agh.status()]);
        });
    },

    render: function (data) {
        const status = data[0] || {};

        let m, s, o;

        m = new form.Map('AdGuardHome');
        s = m.section(form.NamedSection, 'AdGuardHome', 'AdGuardHome', _('Paths'));
        s.anonymous = true;

        o = s.option(form.Value, 'binpath', _('AdGuardHome executable file path'),
            _('Downloaded automatically if missing'));
        o.default = '/usr/bin/AdGuardHome/AdGuardHome';
        o.rmempty = false;

        o = s.option(form.Value, 'configpath', _('Config path'));
        o.default = '/etc/AdGuardHome.yaml';
        o.rmempty = false;

        o = s.option(form.Value, 'workdir', _('Work dir'),
            _('Query logs, database and other files'));
        o.default = '/usr/bin/AdGuardHome';
        o.rmempty = false;

        o = s.option(form.Value, 'logfile', _('Runtime log file path'),
            _('If set to syslog, logs will be written to the system log; if left empty, no logs will be recorded'));
        o.rmempty = true;

        o = s.option(form.Flag, 'verbose', _('Verbose log'));
        o.default = '0';
        o.rmempty = false;

        return m.render().then(function (node) {
            return E('div', {}, [E('h2', {}, _('AdGuard Home')), node]);
        });
    }
});
