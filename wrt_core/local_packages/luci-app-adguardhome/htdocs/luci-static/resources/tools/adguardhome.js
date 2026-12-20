'use strict';
'require baseclass';
'require rpc';
'require request';
'require poll';
'require ui';

const callRCList = rpc.declare({
    object: 'rc',
    method: 'list',
    params: ['name'],
    expect: { '': {} }
});

const callRCInit = rpc.declare({
    object: 'rc',
    method: 'init',
    params: ['name', 'action'],
    expect: { '': {} }
});

function endpoint(name) {
    return L.url('admin', 'services', 'AdGuardHome', name);
}

function getJSON(name, data) {
    return request.get(endpoint(name), data).then(function (res) { return res.json(); });
}

function getText(name, data) {
    return request.get(endpoint(name), data).then(function (res) { return res.text(); });
}

function postJSON(name, data) {
    return request.post(endpoint(name), data).then(function (res) { return res.json(); });
}

function failureText(status) {
    const detail = status.failure_detail || '';
    switch (status.failure) {
        case 'core-missing':
            return _('Core binary not found') + ': ' + detail;
        case 'core-unusable':
            return _('Core binary is not executable') + ': ' + detail;
        case 'config-missing':
            return _('Config file not found') + ': ' + detail;
        case 'ipset-missing':
            return _('Referenced ipset file not found') + ': ' + detail;
        case 'redirect-not-applied':
            return _('Redirect rules are not applied');
        default:
            return detail !== '' ? _('Service not running') + ' (exit ' + detail + ')' : _('Not running');
    }
}

function modeStatusText(status) {
    if (status.work_mode === 'off') return _('Off');
    const needsRedirect = status.mode === 'redirect' || status.mode === 'dnsmasq-upstream' || status.mode === 'exchange';
    const effective = status.running && (!needsRedirect || status.redirect);
    return effective ? _('Effective') : failureText(status);
}

function webStatusText(status) {
    if (status.web_ok) return _('Ready');
    if (!status.running) return failureText(status);
    return status.web_code ? _('Web UI unreachable') + ' (HTTP ' + status.web_code + ')' : _('Web UI unreachable');
}

function webCellContent(status) {
    if (status.web_ok) {
        return E('a', {
            href: 'http://' + window.location.hostname + ':' + (status.httpport || '3000') + '/',
            target: '_blank'
        }, _('Ready'));
    }
    return webStatusText(status);
}

function updateStatusTable(status) {
    const versionEl = document.getElementById('agh_st_version');
    if (versionEl) versionEl.textContent = status.version || _('Not available');

    const runningEl = document.getElementById('agh_st_running');
    if (runningEl) {
        runningEl.textContent = status.running ? _('Running') : _('Not running');
    }

    const modeEl = document.getElementById('agh_st_mode');
    if (modeEl) modeEl.textContent = modeStatusText(status);

    const webEl = document.getElementById('agh_st_web');
    if (webEl) {
        const content = webCellContent(status);
        webEl.textContent = '';
        webEl.appendChild(typeof content === 'string' ? document.createTextNode(content) : content);
    }

    const tailEl = document.getElementById('agh_st_logtail');
    if (tailEl) {
        if (status.log_tail) {
            tailEl.textContent = status.log_tail;
            tailEl.style.display = '';
        } else {
            tailEl.style.display = 'none';
        }
    }
}


function buildStatusHeader(status) {
    status = status || {};
    const divider = 'border-left:1px solid rgba(128,128,128,.35)';
    const versionCell = E('div', { id: 'agh_st_version', style: 'padding:.4em .6em' }, status.version || _('Not available'));
    const runningCell = E('div', { id: 'agh_st_running', style: 'padding:.4em .6em;' + divider },
        status.running ? _('Running') : _('Not running'));
    const modeCell = E('div', { id: 'agh_st_mode', style: 'padding:.4em .6em;' + divider }, modeStatusText(status));
    const webCell = E('div', { id: 'agh_st_web', style: 'padding:.4em .6em;' + divider });
    const webContent = webCellContent(status);
    webCell.appendChild(typeof webContent === 'string' ? document.createTextNode(webContent) : webContent);
    const headerCell = function (label, first) {
        const style = 'font-weight:bold;padding:.4em .6em;border-bottom:1px solid rgba(128,128,128,.35)' +
            (first ? '' : ';' + divider);
        return E('div', { style: style }, label);
    };
    const table = E('div', {
        style: 'display:grid;grid-template-columns:18% 24% 38% 20%;width:100%'
    }, [
        headerCell(_('Version'), true),
        headerCell(_('Status')),
        headerCell(_('Mode')),
        headerCell(_('Web')),
        versionCell,
        runningCell,
        modeCell,
        webCell
    ]);
    poll.add(function () {
        return L.resolveDefault(getJSON('status')).then(function (st) {
            if (!st) return;
            updateStatusTable(st);
        });
    }, 3);
    const logTail = E('pre', {
        id: 'agh_st_logtail',
        style: 'display:none;max-height:12em;overflow:auto;white-space:pre-wrap;margin-top:.5em'
    }, status.log_tail || '');
    if (status.log_tail) logTail.style.display = '';
    return E('div', { class: 'cbi-section', style: 'margin-bottom:1em' }, [
        E('h3', {}, _('Status')),
        table,
        logTail
    ]);
}

const mirrors = [
		'github.cnxiaobai.com',
		'cfgh.ikgy.top',
		'gitproxy.mrhjx.cn',
		'gh.chjina.com',
		'ghp.arslantu.xyz',
		'gh.inkchills.cn',
		'ghproxy.cxkpro.top',
		'github.dpik.top',
		'ghproxy.1888866.xyz',
		'gh.noki.icu',
		'gh.idayer.com',
		'github.ikgy.top',
		'gh.ddlc.top',
		'gh.felicity.ac.cn',
		'ghpxy.hwinzniej.top',
		'free.cn.eu.org',
		'gitproxy.127731.xyz',
		'gh.927223.xyz',
		'github.chenc.dev',
		'github.tbap.top',
		'g.z321.cc.cd',
		'git.669966.xyz',
		'ghp.keleyaa.com',
		'gh.sixyin.com',
		'gh.monlor.com',
		'git.yylx.win',
		'jiashu.1win.eu.org',
		'gh.acmsz.top',
		'getgit.love8yun.eu.org',
		'fastgit.cc',
		'gh.nxnow.top',
		'gh.my-website.ccwu.cc',
		'github.ednovas.xyz',
		'ghproxy.imciel.com',
		'gh.07150721.xyz',
		'cdn.gh-proxy.com',
		'gh.qfmc0721.cc.cd',
		'down.mxw.xx.kg',
		'ghproxy.felicity.land',
		'ghfile.geekertao.top',
		'gh.dpik.top',
		'github-proxy.memory-echoes.cn',
		'github.xxlab.tech',
		'gh-proxy.com',
		'gg.z321.cc.cd',
		'ghproxy.monkeyray.net',
		'cdn.akaere.online',
		'xsadwsd.kdns.fr',
		'777.z321.cc.cd'
];

return baseclass.extend({
    mirrors: mirrors,
    endpoint: endpoint,
    buildStatusHeader: buildStatusHeader,

    status: function () {
        return getJSON('status');
    },

    serviceRunning: async function () {
        return (await callRCList('AdGuardHome'))?.AdGuardHome?.running;
    },

    serviceReload: function () {
        return callRCInit('AdGuardHome', 'reload');
    },

    serviceRestart: function () {
        return callRCInit('AdGuardHome', 'restart');
    },

    updateCore: function (force) {
        return getJSON('doupdate', force ? { force: 1 } : {});
    },

    checkUpdate: function (pos) {
        return getJSON('check', { pos: pos || 0 });
    },

    getLog: function (pos) {
        return getJSON('getlog', { pos: pos || 0 });
    },

    clearLog: function () {
        return getJSON('dodellog');
    },




    applyNameVisibility: function () {
        return getJSON('apply_name_visibility');
    },

    testMirror: function () {
        return getJSON('test_mirror');
    },

    mirrorStatus: function () {
        return getJSON('mirror_status');
    },

    testMirrorSpeed: function (mirror) {
        return getJSON('test_mirror_speed', { mirror: mirror || '' });
    },

    mirrorSpeedResult: function () {
        return getText('mirror_speed_result');
    },



    loadTemplate: function () {
        return getText('gettemplateconfig');
    },

    saveConfig: function (content) {
        return postJSON('save_config', { content: content });
    },

    reloadConfig: function () {
        return getJSON('reloadconfig');
    },

    importPreview: function () {
        return getText('import_preview');
    },

    importApply: function () {
        return getText('import_apply');
    },

    importCancel: function () {
        return getText('import_cancel');
    },

    importUpload: function (base64) {
        return postJSON('import_upload', { data: base64 });
    }
});
