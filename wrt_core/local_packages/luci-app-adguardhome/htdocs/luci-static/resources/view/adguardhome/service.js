'use strict';
'require form';
'require view';
'require uci';
'require ui';

'require tools.adguardhome as agh';

return view.extend({
    load: function () {
        return uci.load('AdGuardHome').then(function () {
            return Promise.all([agh.status()]);
        });
    },

    render: function (data) {
        const status = data[0] || {};
        const coreOk = !!status.core_ok;
        const featureLocked = coreOk && !status.running;
        const currentRedirect = uci.get('AdGuardHome', 'AdGuardHome', 'redirect') || 'none';

        let m, s, o;

        m = new form.Map('AdGuardHome');
        s = m.section(form.NamedSection, 'AdGuardHome', 'AdGuardHome', _('Service'));
        s.anonymous = true;

        const enabledVal = uci.get('AdGuardHome', 'AdGuardHome', 'enabled') || '0';
        const workModeOf = function () {
            const stored = uci.get('AdGuardHome', 'AdGuardHome', 'work_mode');
            if (stored === 'off' || stored === 'standalone' || stored === 'redirect' ||
                stored === 'upstream' || stored === 'exchange') {
                return stored;
            }
            if (enabledVal !== '1') return 'off';
            switch (currentRedirect) {
                case 'redirect': return 'redirect';
                case 'dnsmasq-upstream': return 'upstream';
                case 'exchange': return 'exchange';
                default: return 'standalone';
            }
        };

        if (coreOk && !featureLocked) {
            o = s.option(form.ListValue, '_work_mode', _('Working mode'),
                _('Off stops the service. The other modes run the core and decide how DNS queries reach it.'));
            o.value('off', _('Off'));
            o.value('standalone', _('Core only'));
            o.value('redirect', _('Redirect 53 port to AdGuardHome'));
            o.value('upstream', _('Run as dnsmasq upstream server'));
            o.value('exchange', _('Use port 53 to replace dnsmasq'));
            o.default = 'standalone';
            o.rmempty = false;
            o.load = function () { return workModeOf(); };
            o.write = function (section_id, formvalue) {
                uci.set('AdGuardHome', section_id, 'work_mode', formvalue);
                uci.unset('AdGuardHome', section_id, 'enabled');
                uci.unset('AdGuardHome', section_id, 'redirect');
                uci.unset('AdGuardHome', section_id, 'sub_port');
                return true;
            };
            o.remove = function () { return true; };
        } else {
            o = s.option(form.DummyValue, '_work_mode_locked', _('Working mode'));
            o.cfgvalue = function () {
                const labels = {
                    off: _('Off'),
                    standalone: _('Core only'),
                    redirect: _('Redirect 53 port to AdGuardHome'),
                    upstream: _('Run as dnsmasq upstream server'),
                    exchange: _('Use port 53 to replace dnsmasq'),
                };
                const reason = !coreOk ? _('No usable AdGuard Home core') : _('AdGuard Home is not running');
                let text = labels[workModeOf()];
                return `${text} (${reason})`;
            };
        }

        o = s.option(form.Value, 'httpport', _('Browser management port'));
        o.default = '3000';
        o.datatype = 'port';
        o.rmempty = false;

        o = s.option(form.Flag, 'waitonboot', _('Wait for network ready on boot'),
            _('After booting, reload the service once when the WAN becomes reachable'));
        o.default = '1';
        o.rmempty = false;

        o = s.option(form.DummyValue, '_service_actions', null,
            _('Apply name visibility: reverse DNS via dnsmasq, IPv6 neighbor sync and the loopback client name'));
        o.cfgvalue = function () {
            const btn = function (title, cls, onclick) {
                return E('button', { class: 'cbi-button ' + cls, click: onclick }, title);
            };
            return E('div', { style: 'display:flex;gap:.5em;flex-wrap:wrap;margin-top:.5em' }, [
                btn(_('Restart Service'), 'cbi-button-negative', function () { return agh.serviceRestart(); }),
                btn(_('Reload Service'), 'cbi-button-action', function () { return agh.serviceReload(); }),
                btn(_('Apply name visibility'), 'cbi-button-action', function () {
                    return agh.applyNameVisibility().then(function (res) {
                        ui.addNotification(null, E('p',
                            res && res.ok ? _('Name visibility applied') : _('Failed: ') + ((res && res.error) || '')));
                        if (res && res.ok) {
                            setTimeout(function () { window.location.reload(); }, 1200);
                        }
                    });
                })
            ]);
        };

        return m.render().then(function (node) {
            return E('div', {}, [E('h2', {}, _('AdGuard Home')), agh.buildStatusHeader(status), node]);
        });
    }
});
