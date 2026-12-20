'use strict';
'require form';
'require view';
'require uci';
'require ui';
'require tools.adguardhome as agh';

let editor = null;

function loadAssets(done) {
    const loaded = [];
    function one(tag, attrs, check) {
        return new Promise(function (resolve) {
            if (check()) { resolve(); return; }
            const el = document.createElement(tag);
            for (const key in attrs) el[key] = attrs[key];
            el.onload = resolve;
            el.onerror = resolve;
            document.head.appendChild(el);
            loaded.push(el);
        });
    }
    Promise.all([
        one('link', { rel: 'stylesheet', href: '/luci-static/resources/codemirror/lib/codemirror.min.css' }, function () { return !!document.querySelector('link[href*="codemirror.min.css"]'); }),
        one('link', { rel: 'stylesheet', href: '/luci-static/resources/codemirror/theme/dracula.min.css' }, function () { return !!document.querySelector('link[href*="dracula.min.css"]'); }),
        one('link', { rel: 'stylesheet', href: '/luci-static/resources/codemirror/addon/fold/foldgutter.min.css' }, function () { return !!document.querySelector('link[href*="foldgutter.min.css"]'); }),
        one('script', { src: '/luci-static/resources/codemirror/lib/codemirror.min.js' }, function () { return !!window.CodeMirror; }),
        one('script', { src: '/luci-static/resources/codemirror/mode/yaml/yaml.min.js' }, function () { return !!window.CodeMirror && !!window.CodeMirror.modes && !!window.CodeMirror.modes.yaml; }),
        one('script', { src: '/luci-static/resources/codemirror/addon/fold/foldcode.min.js' }, function () { return false; }),
        one('script', { src: '/luci-static/resources/codemirror/addon/fold/foldgutter.min.js' }, function () { return false; }),
        one('script', { src: '/luci-static/resources/codemirror/addon/fold/indent-fold.min.js' }, function () { return false; })
    ]).then(done);
}

return view.extend({
    load: function () {
        return Promise.all([
            uci.load('AdGuardHome'),
            agh.status(),
            agh.loadTemplate()
        ]);
    },

    render: function (data) {
        const status = data[1] || {};
        const content = data[2] || '';
        const coreOk = !!status.core_ok;

        const textarea = E('textarea', {
            id: 'agh_yaml_editor',
            style: 'width:100%;min-height:60vh',
            readonly: coreOk ? null : ''
        }, content);

        const message = E('div', { id: 'agh_manual_message' },
            coreOk ? _('Use template / reload to discard unsaved changes') : _('Configuration editing is locked until a working AdGuard Home core is available'));

        const toolbar = E('div', { class: 'cbi-value-field' }, [
            E('input', {
                type: 'button', class: 'cbi-button cbi-button-action', value: _('Load current config'),
                click: function () {
                    agh.loadTemplate().then(function (text) {
                        if (editor) editor.setValue(text || '');
                        else textarea.value = text || '';
                    });
                }
            }),
            ' ',
            E('input', {
                type: 'button', class: 'cbi-button cbi-button-apply', value: _('Save & Apply'),
                disabled: coreOk ? null : '',
                click: function () {
                    const value = editor ? editor.getValue() : textarea.value;
                    agh.saveConfig(value).then(function (res) {
                        if (res && res.ok) {
                            message.textContent = _('Configuration validation passed');
                            ui.addNotification(null, E('p', _('Configuration saved')));
                            agh.serviceReload();
                        } else {
                            message.textContent = _('Configuration validation failed') + ': ' + ((res && res.error) || '');
                        }
                    });
                }
            }),
            ' ',
            E('input', {
                type: 'button', class: 'cbi-button cbi-button-reset', value: _('Reload config'),
                click: function () {
                    agh.reloadConfig().then(function () { window.location.reload(); });
                }
            })
        ]);

        const root = E('div', {}, [
            E('h2', {}, _('Raw Config')),
            toolbar,
            coreOk ? E('div') : E('p', { style: 'color:red;font-weight:bold' },
                _('Configuration editing is locked until a working AdGuard Home core is available')),
            textarea,
            message
        ]);

        loadAssets(function () {
            if (window.CodeMirror) {
                editor = window.CodeMirror.fromTextArea(textarea, {
                    mode: 'text/yaml',
                    styleActiveLine: true,
                    lineNumbers: true,
                    theme: 'dracula',
                    lineWrapping: true,
                    foldGutter: true,
                    gutters: ['CodeMirror-linenumbers', 'CodeMirror-foldgutter'],
                    matchBrackets: true,
                    readOnly: coreOk ? false : true
                });
                editor.setSize('100%', '70vh');
                window.addEventListener('resize', function () { editor.refresh(); });
            }
        });

        return root;
    },

    handleSave: null,
    handleSaveApply: null,
    handleReset: null
});
