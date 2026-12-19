(function () {
  'use strict';

  var csrfToken = '';
  var currentPage = 'overview';
  var toastTimer = null;
  var permState = null;
  var devicesState = [];
  var lastCreatedShare = null;
  var friendsState = { friends: [], incoming: [], outgoing: [] };
  var shareState = [];
  var trustState = { pending: [], outgoing: [] };
  var logsState = { core: [], web: [], activity: [] };
  var routeSettingsState = { sharedLans: [], autoRoute: true };

  function $(id) { return document.getElementById(id); }

  function esc(value) {
    if (value === null || value === undefined) return '';
    return String(value)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function shortKey(key) {
    if (!key) return '—';
    var s = String(key);
    return s.length > 16 ? s.slice(0, 12) + '…' : s;
  }

  function fmtTime(value) {
    if (!value) return '—';
    var d = new Date(value);
    if (isNaN(d.getTime())) return String(value);
    return d.toLocaleString();
  }

  function badge(text, cls) {
    return '<span class="badge ' + (cls || '') + '">' + esc(text) + '</span>';
  }

  function toast(message, isError) {
    var box = $('toast');
    if (!box) return;
    box.textContent = message || '';
    box.className = 'toast ' + (isError ? 'err' : 'ok');
    if (toastTimer) clearTimeout(toastTimer);
    toastTimer = setTimeout(function () {
      box.className = 'toast hidden';
    }, isError ? 6000 : 3500);
  }

  function setBanner(message) {
    var box = $('globalBanner');
    if (!box) return;
    if (!message) {
      box.textContent = '';
      box.className = 'banner hidden';
      return;
    }
    box.textContent = message;
    box.className = 'banner';
  }

  function encodeQuery(params) {
    var parts = [];
    Object.keys(params).forEach(function (key) {
      parts.push(encodeURIComponent(key) + '=' + encodeURIComponent(params[key]));
    });
    return parts.join('&');
  }

  async function rawFetch(path, options) {
    var opts = options || {};
    var headers = {};
    var init = { method: opts.method || 'GET', headers: headers, credentials: 'same-origin', cache: 'no-store' };
    if (opts.body !== undefined) {
      headers['Content-Type'] = 'application/json';
      init.body = JSON.stringify(opts.body);
    }
    if (csrfToken && init.method === 'POST') headers['X-CSRF-Token'] = csrfToken;
    var res = await fetch(path, init);
    var data = null;
    try { data = await res.json(); } catch (_) { data = null; }
    return { res: res, data: data };
  }

  async function api(path, options) {
    var result = await rawFetch(path, options);
    var res = result.res;
    var data = result.data;
    if (res.status === 401 && path !== '/api/login') {
      csrfToken = '';
      showLogin('会话已过期，请重新登录');
      var authError = new Error((data && data.error) || '未登录');
      authError.handled = true;
      authError.status = 401;
      throw authError;
    }
    if (!res.ok || (data && data.ok === false)) {
      var err = new Error((data && data.error) || ('请求失败（HTTP ' + res.status + '）'));
      err.status = res.status;
      err.data = data;
      throw err;
    }
    return data || {};
  }

  function busyButton(button, busy) {
    if (!button) return;
    if (busy) {
      button.dataset.originalDisabled = button.disabled ? '1' : '0';
      button.disabled = true;
    } else if (button.isConnected) {
      button.disabled = button.dataset.originalDisabled === '1';
    }
  }

  function requireConfirm(message) {
    return window.confirm(message);
  }

  // ---------------- login / session ----------------

  function showLogin(message) {
    var app = $('appView');
    var login = $('loginView');
    if (app) app.classList.add('hidden');
    if (login) login.classList.remove('hidden');
    var error = $('loginError');
    if (error) error.textContent = message || '';
    closeModal();
  }

  function showApp() {
    var app = $('appView');
    var login = $('loginView');
    if (login) login.classList.add('hidden');
    if (app) app.classList.remove('hidden');
  }

  async function loginWithPassword(password) {
    var result = await rawFetch('/api/login', { method: 'POST', body: { password: password } });
    var res = result.res;
    var data = result.data || {};
    if (!res.ok || data.ok === false) {
      throw new Error(data.error || '登录失败');
    }
    csrfToken = data.csrfToken || '';
    showApp();
    switchPage('overview');
  }

  async function bootSession() {
    try {
      var result = await rawFetch('/api/session', {});
      if (result.res.ok && result.data && result.data.csrfToken) {
        csrfToken = result.data.csrfToken;
        showApp();
        switchPage('overview');
        return;
      }
    } catch (_) { /* ignore */ }
    showLogin('');
  }

  async function logout() {
    try {
      await api('/api/logout', { method: 'POST', body: {} });
    } catch (err) {
      if (!err.handled) toast(err.message, true);
    }
    csrfToken = '';
    showLogin('已退出登录');
  }

  // ---------------- modal ----------------

  function closeModal() {
    var modal = $('modal');
    if (modal) modal.classList.add('hidden');
    var card = $('modalCard');
    if (card) card.innerHTML = '';
    permState = null;
  }

  function showModalHtml(html) {
    var modal = $('modal');
    var card = $('modalCard');
    if (!modal || !card) return;
    card.innerHTML = html;
    modal.classList.remove('hidden');
  }

  // ---------------- navigation ----------------

  var pageTitles = {
    overview: ['概览', '核心状态、版本、网络诊断与转发概况'],
    devices: ['设备', '核心连接、同账号设备、好友设备与逐设备权限'],
    friends: ['好友与信任', '账号激活、好友申请、分享码、信任请求'],
    services: ['服务与转发', '本机发布服务、活跃转发与本机访问映射'],
    settings: ['设置', 'TUN、自动连接、账号服务地址、自定义灯塔与 systemd 提示'],
    logs: ['日志与活动', '核心日志与 Web 管理操作记录']
  };

  function switchPage(page) {
    currentPage = page;
    document.querySelectorAll('.nav-btn').forEach(function (btn) {
      btn.classList.toggle('active', btn.getAttribute('data-page') === page);
    });
    ['overview', 'devices', 'friends', 'services', 'settings', 'logs'].forEach(function (name) {
      var section = $(name + 'Page');
      if (section) section.classList.toggle('hidden', name !== page);
    });
    var title = pageTitles[page] || ['Gullix', ''];
    var titleEl = $('pageTitle');
    var subEl = $('pageSubtitle');
    if (titleEl) titleEl.textContent = title[0];
    if (subEl) subEl.textContent = title[1];
    loadPage(page);
  }

  async function loadPage(page) {
    setBanner('');
    if (page === 'overview') await loadOverview();
    else if (page === 'devices') await loadDevices();
    else if (page === 'friends') await loadFriends();
    else if (page === 'services') await loadServices();
    else if (page === 'settings') await loadSettings();
    else if (page === 'logs') await loadLogs();
  }

  function updateCorePill(core) {
    var pill = $('corePill');
    if (!pill) return;
    if (core && core.reachable) {
      pill.className = 'pill ok';
      pill.textContent = core.managedByWeb ? '核心在线 · Web 启动' : '核心在线 · 已附加';
    } else if (core && core.managedByWeb) {
      pill.className = 'pill warn';
      pill.textContent = '核心启动中';
    } else {
      pill.className = 'pill bad';
      pill.textContent = '核心离线';
    }
  }

  // ---------------- overview ----------------

  function renderOverview(data) {
    var page = $('overviewPage');
    if (!page) return;
    var core = data.core || {};
    updateCorePill(core);
    var identity = data.localIdentity || {};
    var config = data.config || {};
    var version = data.version || null;
    var diag = data.networkDiagnostic || null;
    var tunOn = data.tunOn === true;
    var accountUrl = data.accountServiceURL || {};
    var versionText = version ? (version.version || '') + (version.commit ? ' (' + String(version.commit).slice(0, 12) + ')' : '') : '核心离线';
    var platformText = version ? [version.platform, version.go, version.date].filter(Boolean).join(' · ') : '—';
    var cards = [
      ['核心状态', core.reachable ? '在线' : (core.message || '离线')],
      ['核心版本', versionText],
      ['构建信息', platformText],
      ['设备名称', identity.name || config.name || '—'],
      ['本机公钥', identity.publicKey || config.publicKey || '—', true],
      ['TUN 状态', tunOn ? '已开启' : '未开启'],
      ['在线设备数', data.onlineDevices !== undefined ? data.onlineDevices : '—'],
      ['活跃转发数', data.forwardCount !== undefined ? data.forwardCount : '—'],
      ['已发布服务数', data.publishedCount !== undefined ? data.publishedCount : '—'],
      ['同账号自动连接', data.autoConnectSameAccount ? '已开启' : '已关闭'],
      ['账号激活状态', data.accountActivated ? '已激活' : '未激活'],
      ['账号服务地址', accountUrl.effective || '—', true],
      ['数据目录', data.dataDir || '—', true]
    ];
    var cardsHtml = cards.map(function (card) {
      return '<div class="card"><div class="k">' + esc(card[0]) + '</div><div class="v' + (card[2] ? ' mono' : '') + '">' + esc(card[1]) + '</div></div>';
    }).join('');
    var diagHtml = '';
    if (diag) {
      diagHtml = '<div class="kv">' +
        '<div class="k">诊断状态</div><div class="v">' + esc(diag.state || '—') + ' ' + (diag.reachable ? badge('可直达', 'ok') : badge('未确认', 'warn')) + '</div>' +
        '<div class="v k">映射地址</div><div class="v">' + esc(diag.mappedAddr || '—') + '</div>' +
        '<div class="k">NAT 映射 / 过滤</div><div class="v">' + esc((diag.mapping || '—') + ' / ' + (diag.filtering || '—')) + '</div>' +
        '<div class="k">诊断服务器</div><div class="v">' + esc(diag.server || '—') + '</div>' +
        '<div class="k">检查时间</div><div class="v">' + esc(fmtTime(diag.checkedAt)) + '</div>' +
        '<div class="k">范围 / 详情</div><div class="v">' + esc((diag.scope || '—') + ' ' + (diag.detail || '')) + '</div>' +
        '</div>';
    } else {
      diagHtml = '<div class="empty">' + (core.reachable ? '暂无网络诊断数据' : '核心未运行，启动核心后显示网络诊断与转发统计') + '</div>';
    }
    var actions = '<div class="btn-row">' +
      '<button type="button" data-action="core-start"' + (core.reachable ? ' disabled' : '') + '>启动核心</button>' +
      '<button type="button" class="secondary" data-action="core-restart"' + (!core.reachable ? ' disabled' : '') + '>重启核心</button>' +
      '<button type="button" class="danger" data-action="core-stop"' + ((!core.reachable && !core.managedByWeb) ? ' disabled' : '') + '>停止核心</button>' +
      '</div><p class="note">优先附加已有核心；核心未运行时按配置启动独立核心（不使用 --managed）。停止核心会释放现有连接、转发与 TUN，Web 管理界面保持运行；关闭浏览器不会停止核心。</p>';
    var errorHtml = data.coreError ? '<div class="banner">' + esc(data.coreError) + '</div>' : '';
    page.innerHTML = errorHtml +
      '<div class="panel"><div class="panel-head"><h3>核心生命周期</h3>' + badge(core.managedByWeb ? 'Web 启动' : '外部/未启动', core.managedByWeb ? 'blue' : '') + '</div>' + actions + '</div>' +
      '<div class="panel"><div class="panel-head"><h3>节点概况</h3>' + (core.pid ? '<span class="muted small">PID ' + esc(core.pid) + '</span>' : '') + '</div><div class="cards">' + cardsHtml + '</div></div>' +
      '<div class="panel"><div class="panel-head"><h3>网络诊断</h3><span class="muted small">' + esc(data.network || '') + '</span></div>' + diagHtml + '</div>';
  }

  async function loadOverview() {
    var page = $('overviewPage');
    if (page) page.innerHTML = '<div class="panel">正在读取核心状态…</div>';
    try {
      var data = await api('/api/overview');
      renderOverview(data);
    } catch (err) {
      if (!page) return;
      page.innerHTML = '<div class="panel"><div class="error">' + esc(err.message) + '</div></div>';
    }
  }

  // ---------------- devices ----------------

  function deviceOnline(device) {
    var state = String(device.status || '').toLowerCase();
    return state === 'online' || state === 'connected' || state === '已连接';
  }

  function renderDevices(data) {
    var page = $('devicesPage');
    if (!page) return;
    devicesState = data.devices || [];
    var rows = devicesState.map(function (device) {
      var key = device.publicKey || '';
      var online = deviceOnline(device);
      var statusBadge = online ? badge(device.status || 'Online', 'ok') : badge(device.status || 'Offline', '');
      var flags = '';
      if (device.accountPeer) flags += badge('同账号', 'blue');
      if (device.friend) flags += badge('好友', 'blue');
      if (device.trusted) flags += badge('已信任', 'ok');
      if (device.blocked) flags += badge('已拉黑', 'bad');
      if (device.lighthouse) flags += badge('灯塔', 'warn');
      var actions = '<div class="btn-row">';
      actions += '<button type="button" class="secondary small" data-action="device-permission" data-key="' + esc(key) + '" data-name="' + esc(device.name || '') + '">权限</button>';
      if (online) actions += '<button type="button" class="ghost small" data-action="device-disconnect" data-name="' + esc(key || device.name || '') + '">断开</button>';
      else actions += '<button type="button" class="ghost small" data-action="device-reconnect" data-name="' + esc(key || device.name || '') + '">重连</button>';
      actions += '<button type="button" class="ghost small" data-action="device-remove" data-name="' + esc(key || device.name || '') + '">移除</button>';
      if (!device.lighthouse) {
        actions += device.trusted
          ? '<button type="button" class="ghost small" data-action="device-trust" data-key="' + esc(key) + '" data-remove="1">移除信任</button>'
          : '<button type="button" class="ghost small" data-action="device-trust" data-key="' + esc(key) + '" data-name="' + esc(device.name || '') + '">信任</button>';
      }
      actions += device.blocked
        ? '<button type="button" class="ghost small" data-action="device-block" data-key="' + esc(key) + '" data-remove="1">解除拉黑</button>'
        : '<button type="button" class="danger small" data-action="device-block" data-key="' + esc(key) + '">拉黑</button>';
      actions += '</div>';
      return '<tr>' +
        '<td class="wrap"><strong>' + esc(device.name || '未命名') + '</strong><div class="muted small mono" title="' + esc(key) + '">' + esc(key || '—') + '</div></td>' +
        '<td>' + statusBadge + '<div class="btn-row">' + flags + '</div></td>' +
        '<td class="wrap mono">' + esc(device.addr || '—') + '</td>' +
        '<td class="wrap mono">' + esc(device.tunAddr || '—') + '</td>' +
        '<td>' + esc(device.forwardNum !== undefined ? device.forwardNum : '—') + '</td>' +
        '<td class="actions">' + actions + '</td>' +
        '</tr>';
    }).join('');
    page.innerHTML =
      '<div class="panel"><div class="panel-head"><h3>连接设备</h3><span class="muted small">按公钥或 host:port 发起连接</span></div>' +
      '<form id="deviceConnectForm" class="form-grid">' +
      '<div><label for="connectTarget">目标设备公钥或 host:port</label><input id="connectTarget" placeholder="64 位公钥或 192.168.1.10:5502" required></div>' +
      '<div><label for="connectExpected">固定对端公钥（可选，仅地址连接时校验）</label><input id="connectExpected" placeholder="64 位十六进制公钥"></div>' +
      '<div><button type="submit">连接</button></div>' +
      '</form></div>' +
      '<div class="panel"><div class="panel-head"><h3>设备列表</h3><span class="muted small">共 ' + devicesState.length + ' 台（核心连接与账号/好友设备）</span></div>' +
      '<div class="table-wrap"><table><thead><tr><th>名称 / 公钥</th><th>状态 / 标记</th><th>地址</th><th>TUN 地址</th><th>转发</th><th>操作</th></tr></thead><tbody>' +
      (rows || '<tr><td colspan="6" class="empty">暂无设备</td></tr>') +
      '</tbody></table></div></div>';
    bindSubmit('deviceConnectForm', async function () {
      var target = $('connectTarget').value.trim();
      var expected = $('connectExpected').value.trim();
      if (!target) throw new Error('请填写目标设备公钥或 host:port 地址');
      await api('/api/devices/connect', { method: 'POST', body: { target: target, expectedKey: expected } });
      toast('已发起连接请求');
      await loadDevices();
    });
  }

  async function loadDevices() {
    var page = $('devicesPage');
    if (page) page.innerHTML = '<div class="panel">正在读取设备…</div>';
    try {
      var data = await api('/api/devices');
      renderDevices(data);
    } catch (err) {
      if (!page) return;
      page.innerHTML = '<div class="panel"><div class="error">' + esc(err.message) + '</div></div>';
    }
  }

  function isWholeForward(grant) {
    return grant.capability === 'forward.access' && !grant.network && !grant.protocol && !grant.portStart && !grant.portEnd;
  }

  function isForwardRule(grant) {
    return grant.capability === 'forward.access' && !isWholeForward(grant);
  }

  function forwardRuleSummary(rule) {
    var address = rule.network ? rule.network : '任意地址';
    var protocol = rule.protocol ? String(rule.protocol).toUpperCase() : '任意协议';
    var port = (!rule.portStart && !rule.portEnd) ? '任意端口' : (rule.portStart === rule.portEnd ? String(rule.portStart) : String(rule.portStart) + '–' + String(rule.portEnd));
    return address + ' · ' + protocol + ' · ' + port;
  }

  async function openPermissions(key, name) {
    if (!key) {
      toast('设备缺少公钥，无法查看权限', true);
      return;
    }
    permState = { key: key, name: name || '', grants: null, routes: [], accountPeer: false, error: '', busy: false, draft: { network: '', protocol: '', portStart: '', portEnd: '' } };
    showModalHtml('<div class="modal-head"><h3>设备权限</h3><button type="button" class="ghost small" data-action="modal-close">关闭</button></div><div class="muted">正在读取权限…</div>');
    try {
      var data = await api('/api/devices/permissions?' + encodeQuery({ publicKey: key }));
      if (!permState) return;
      permState.grants = data.grants || [];
      permState.routes = data.routes || [];
      permState.accountPeer = !!data.accountPeer;
      renderPermissionModal();
    } catch (err) {
      if (!permState) return;
      permState.error = err.message;
      renderPermissionModal();
    }
  }

  function renderPermissionModal() {
    if (!permState) return;
    var grants = permState.grants || [];
    var tun = grants.some(function (g) { return g.capability === 'tun.join'; });
    var forwardAll = grants.some(isWholeForward);
    permState.rules = grants.filter(isForwardRule);
    var draft = permState.draft || { network: '', protocol: '', portStart: '', portEnd: '' };
    var routeLabels = {
      installed: '已安装', denied: '未授权', disabled: '自动路由已关闭', conflict: '冲突',
      error: '安装失败', tun_inactive: 'TUN 未开启', peer_offline: '对端离线'
    };
    var routeRows = (permState.routes || []).map(function (route, index) {
      var stateText = routeLabels[route.state] || route.state || '';
      var detail = route.detail ? ' · ' + route.detail : '';
      return '<div class="rule-item"><div><div class="mono">' + esc(route.network) + '</div>' +
        '<div class="muted small">' + esc(stateText) + esc(detail) + '</div></div>' +
        '<label class="switch-inline"><input type="checkbox" class="perm-route-toggle" data-index="' + index + '"' +
        (route.authorized ? ' checked' : '') + (permState.busy ? ' disabled' : '') + '> 允许</label></div>';
    }).join('');
    var routeSection = '<div class="sep"></div><h3>对端共享局域网路由</h3>' +
      '<p class="note">' + (permState.accountPeer
        ? '同账号设备默认允许对端共享的局域网网段；关闭某个网段后将拒绝该网段。实际访问仍需双方开启 TUN 并完成组网。'
        : '跨账号/手动信任设备默认拒绝共享局域网路由；需逐网段授权。必须同时允许 TUN 组网（tun.join）。') + '</p>' +
      ((permState.routes || []).length ? '<div class="rule-list">' + routeRows + '</div>'
        : '<div class="empty">对端尚未通告共享局域网网段（需双方开启 TUN 且对端配置了共享网段）</div>');
    var rulesHtml = permState.rules.length
      ? permState.rules.map(function (rule, index) {
          return '<div class="rule-item"><span class="mono">' + esc(forwardRuleSummary(rule)) + '</span>' +
            '<button type="button" class="danger small" data-action="perm-delete-rule" data-index="' + index + '"' + (permState.busy ? ' disabled' : '') + '>删除规则</button></div>';
        }).join('')
      : '<div class="empty">暂无规则（默认拒绝所有已发布服务）</div>';
    var editor = forwardAll
      ? '<p class="note">当前为“全部允许”。关闭总开关后进入默认拒绝并显示细规则；已保存的细规则会保留并在关闭全部允许后生效。</p>'
      : '<div class="sep"></div><h3>服务访问规则（未开启“全部允许”时生效）</h3>' +
        '<div class="rule-list">' + rulesHtml + '</div>' +
        '<div class="form-grid">' +
        '<div><label for="permRuleNetwork">目标地址 / CIDR（留空 = 任意）</label><input id="permRuleNetwork" value="' + esc(draft.network) + '" placeholder="例如 10.0.0.0/8 或 fd00::/8"></div>' +
        '<div><label for="permRuleProtocol">协议</label><select id="permRuleProtocol">' +
        '<option value=""' + (draft.protocol === '' ? ' selected' : '') + '>任意</option>' +
        '<option value="tcp"' + (draft.protocol === 'tcp' ? ' selected' : '') + '>TCP</option>' +
        '<option value="udp"' + (draft.protocol === 'udp' ? ' selected' : '') + '>UDP</option></select></div>' +
        '<div><label for="permRulePortStart">起始端口（可选）</label><input id="permRulePortStart" inputmode="numeric" value="' + esc(draft.portStart) + '" placeholder="任意"></div>' +
        '<div><label for="permRulePortEnd">结束端口（可选）</label><input id="permRulePortEnd" inputmode="numeric" value="' + esc(draft.portEnd) + '" placeholder="任意"></div>' +
        '<div><button type="button" data-action="perm-add-rule"' + (permState.busy ? ' disabled' : '') + '>添加规则</button></div>' +
        '</div><p class="note">多条规则取并集；只填一个端口时按单个端口处理；全局转发目标黑名单始终优先，任何规则都无法绕过。</p>';
    showModalHtml(
      '<div class="modal-head"><h3>设备权限</h3><button type="button" class="ghost small" data-action="modal-close">关闭</button></div>' +
      '<div class="muted small">' + esc(permState.name || '设备') + ' · <span class="mono" title="' + esc(permState.key) + '">' + esc(permState.key) + '</span></div>' +
      '<div class="sep"></div>' +
      '<div class="switch-row"><div><div class="title">允许 TUN 组网（tun.join）</div><div class="desc">控制该设备是否可参与 TUN 组网；实际组网仍需双方开启 TUN。</div></div>' +
      '<input type="checkbox" id="permTun"' + (tun ? ' checked' : '') + (permState.busy ? ' disabled' : '') + '></div>' +
      routeSection +
      '<div class="sep"></div><div class="switch-row"><div><div class="title">允许访问全部已发布服务</div><div class="desc">forward.access 空条件；开启时隐藏并保留已有细规则。</div></div>' +
      '<input type="checkbox" id="permForwardAll"' + (forwardAll ? ' checked' : '') + (permState.busy ? ' disabled' : '') + '></div>' +
      editor +
      '<div class="error">' + esc(permState.error || '') + '</div>'
    );
    var tunInput = $('permTun');
    if (tunInput) {
      tunInput.addEventListener('change', function () {
        mutatePermission({ publicKey: permState.key, capability: 'tun.join', remove: !tunInput.checked });
      });
    }
    var fullInput = $('permForwardAll');
    if (fullInput) {
      fullInput.addEventListener('change', function () {
        mutatePermission({ publicKey: permState.key, capability: 'forward.access', remove: !fullInput.checked });
      });
    }
    var routeInputs = document.querySelectorAll('.perm-route-toggle');
    routeInputs.forEach(function (input) {
      input.addEventListener('change', function () {
        var route = (permState.routes || [])[Number(input.dataset.index)];
        if (!route) return;
        mutatePermission({ publicKey: permState.key, capability: 'lan.route', network: route.network, remove: !input.checked });
      });
    });
  }

  async function mutatePermission(payload) {
    if (!permState || permState.busy) return;
    permState.busy = true;
    permState.error = '';
    renderPermissionModal();
    try {
      var result = await api('/api/devices/permissions', { method: 'POST', body: payload });
      if (result && Array.isArray(result.grants)) {
        permState.grants = result.grants;
        if (Array.isArray(result.routes)) permState.routes = result.routes;
        if (typeof result.accountPeer === 'boolean') permState.accountPeer = result.accountPeer;
      } else {
        var refreshed = await api('/api/devices/permissions?' + encodeQuery({ publicKey: permState.key }));
        permState.grants = refreshed.grants || [];
        permState.routes = refreshed.routes || [];
        permState.accountPeer = !!refreshed.accountPeer;
      }
      if (payload.capability === 'forward.access' && payload.remove === false && !payload.network && !payload.protocol && !payload.portStart && !payload.portEnd) {
        // Full access toggled; fine rules are preserved server-side and hidden.
      }
      toast('设备权限已更新');
    } catch (err) {
      if (err && err.handled) {
        closeModal();
        return;
      }
      permState.error = err && err.message ? err.message : String(err);
    } finally {
      if (permState) permState.busy = false;
      renderPermissionModal();
    }
  }

  function validateForwardRuleInput(network, protocol, portStart, portEnd) {
    var net = String(network || '').trim();
    if (net) {
      if (net.indexOf('%') >= 0) return '目标地址不能包含 zone（%）；请输入有效的 IP 或 CIDR';
      var slash = net.indexOf('/');
      var host = slash >= 0 ? net.slice(0, slash) : net;
      var bitsText = slash >= 0 ? net.slice(slash + 1) : '';
      if (!host) return '请输入有效的目标地址或 CIDR';
      var v4 = /^(\d{1,3}\.){3}\d{1,3}$/.test(host);
      var isV4 = false;
      if (v4) {
        var parts = host.split('.');
        for (var i = 0; i < parts.length; i++) {
          var n = Number(parts[i]);
          if (!Number.isInteger(n) || n < 0 || n > 255) return 'IPv4 地址无效';
        }
        isV4 = true;
      } else if (host.indexOf(':') < 0 || !/^[0-9a-fA-F:.]+$/.test(host)) {
        return '请输入有效的目标地址或 CIDR（IPv4/IPv6）';
      }
      if (slash >= 0) {
        if (!/^[0-9]+$/.test(bitsText)) return 'CIDR 前缀长度无效';
        var bits = Number(bitsText);
        if (bits < 0 || bits > (isV4 ? 32 : 128)) return 'CIDR 前缀长度超出范围';
      }
    }
    var proto = String(protocol || '').toLowerCase();
    if (proto !== '' && proto !== 'tcp' && proto !== 'udp') return '协议仅支持任意、TCP 或 UDP';
    if (portStart < 0 || portStart > 65535 || portEnd < 0 || portEnd > 65535) return '端口必须在 0–65535 范围内';
    if (portStart > 0 && portEnd > 0 && portStart > portEnd) return '起始端口不能大于结束端口';
    return '';
  }

  function collectPermissionRuleDraft() {
    if (!permState) return null;
    var draft = {
      network: $('permRuleNetwork') ? $('permRuleNetwork').value.trim() : '',
      protocol: $('permRuleProtocol') ? $('permRuleProtocol').value : '',
      portStart: $('permRulePortStart') ? $('permRulePortStart').value.trim() : '',
      portEnd: $('permRulePortEnd') ? $('permRulePortEnd').value.trim() : ''
    };
    permState.draft = draft;
    return draft;
  }

  async function addPermissionRule() {
    if (!permState || permState.busy) return;
    var draft = collectPermissionRuleDraft();
    if (!draft) return;
    var start = draft.portStart === '' ? 0 : Number(draft.portStart);
    var end = draft.portEnd === '' ? 0 : Number(draft.portEnd);
    if (!Number.isInteger(start) || !Number.isInteger(end) || start < 0 || end < 0 || start > 65535 || end > 65535) {
      permState.error = '端口必须为 0–65535 的整数（留空表示任意）';
      renderPermissionModal();
      return;
    }
    if (start === 0 && end !== 0) start = end;
    if (end === 0 && start !== 0) end = start;
    var problem = validateForwardRuleInput(draft.network, draft.protocol, start, end);
    if (problem) {
      permState.error = problem;
      renderPermissionModal();
      return;
    }
    permState.draft = { network: '', protocol: '', portStart: '', portEnd: '' };
    await mutatePermission({
      publicKey: permState.key,
      capability: 'forward.access',
      network: draft.network,
      protocol: draft.protocol.toLowerCase(),
      portStart: start,
      portEnd: end,
      remove: false
    });
  }

  async function deletePermissionRule(index) {
    if (!permState || permState.busy) return;
    var rule = (permState.rules || [])[index];
    if (!rule) return;
    await mutatePermission({
      publicKey: permState.key,
      capability: 'forward.access',
      network: rule.network || '',
      protocol: rule.protocol || '',
      portStart: rule.portStart || 0,
      portEnd: rule.portEnd || 0,
      remove: true
    });
  }

  // ---------------- friends / account / shares / trust ----------------

  function bindSubmit(id, handler) {
    var form = $(id);
    if (!form) return;
    form.addEventListener('submit', async function (event) {
      event.preventDefault();
      var button = form.querySelector('button[type="submit"]');
      if (button) button.disabled = true;
      try {
        await handler();
      } catch (err) {
        if (err && err.handled) return;
        toast(err && err.message ? err.message : String(err), true);
      } finally {
        if (button && button.isConnected) button.disabled = false;
      }
    });
  }

  function accountPanelHtml(data) {
    var activated = !!data.activated;
    var status = data.status || {};
    var body = '';
    if (activated) {
      body = '<div class="kv">' +
        '<div class="k">激活状态</div><div class="v">' + badge('已激活', 'ok') + '</div>' +
        '<div class="k">设备名称</div><div class="v">' + esc(status.name || '—') + '</div>' +
        '<div class="k">账号用户名</div><div class="v">' + esc(status.username || '—') + '</div>' +
        '<div class="k">本机公钥</div><div class="v mono">' + esc(status.publicKey || '—') + '</div>' +
        '<div class="k">激活时间</div><div class="v">' + esc(fmtTime(status.activatedAt)) + '</div>' +
        '</div>';
      if (data.error) body += '<div class="banner">' + esc(data.error) + '</div>';
    } else {
      body = '<p class="note">当前设备尚未激活。导入激活 Key 后可管理好友、分享码与信任请求；激活 Key 仅通过请求体提交并作为 stdin 传给 gullix-init，不会出现在命令行参数、URL、日志或页面中。</p>';
    }
    return '<div class="panel"><div class="panel-head"><h3>账号与激活</h3><div class="btn-row">' +
      (activated ? '<button type="button" class="secondary small" data-action="account-check">验证激活状态</button><button type="button" class="danger small" data-action="account-unbind">解绑当前激活 Key</button>' : '') +
      '</div></div>' + body +
      '<div class="sep"></div>' +
      '<form id="activateForm" class="form-inline">' +
      '<div><label for="activationKey">激活 Key（GX1- 开头，输入框隐藏显示）</label><input id="activationKey" type="password" autocomplete="off" placeholder="GX1-…" required></div>' +
      '<button type="submit">' + (activated ? '重新激活' : '激活设备') + '</button>' +
      '</form><p class="note">重新激活会替换当前账号绑定；解绑会撤销服务端当前设备 token 并保留本机身份，可用新 Key 重新激活。</p></div>';
  }

  function sharePanelHtml() {
    var createdHtml = '';
    if (lastCreatedShare) {
      createdHtml = '<div class="created-code"><strong>新分享码（明文只显示一次，请立即保存）：</strong>' +
        '<span class="code">' + esc(lastCreatedShare.code) + '</span>' +
        '<div class="btn-row"><button type="button" class="secondary small" data-action="share-copy">复制分享码</button>' +
        '<button type="button" class="secondary small" data-action="share-hide-created">我已保存，隐藏</button>' +
        '<span class="muted small">有效期至 ' + esc(fmtTime(lastCreatedShare.expiresAt)) + (lastCreatedShare.singleUse ? ' · 一次性' : '') + '</span></div></div>';
    }
    var rows = (shareState || []).map(function (share) {
      var revoked = !!share.revoked || share.status === 'revoked';
      var expired = !!share.expired || share.status === 'expired';
      var statusText = revoked ? '已吊销' : (expired ? '已过期' : '有效');
      var statusClass = revoked ? 'bad' : (expired ? 'warn' : 'ok');
      return '<tr><td class="mono">' + esc(share.codePrefix || '—') + '</td><td>' + badge(statusText, statusClass) + '</td>' +
        '<td>' + esc(share.usedCount !== undefined ? share.usedCount : '—') + (share.singleUse ? '（一次性）' : '') + '</td>' +
        '<td>' + esc(fmtTime(share.createdAt)) + '</td><td>' + esc(fmtTime(share.expiresAt)) + '</td>' +
        '<td class="actions"><button type="button" class="danger small" data-action="share-revoke" data-id="' + esc(share.shareId || '') + '"' + ((revoked || expired) ? ' disabled' : '') + '>吊销</button></td></tr>';
    }).join('');
    return '<div class="panel"><div class="panel-head"><h3>分享码</h3><span class="muted small">列表仅显示前缀；明文只在创建时返回一次，服务端不保存 UI 状态</span></div>' +
      '<form id="shareCreateForm" class="form-inline">' +
      '<div><label for="shareExpires">有效期</label><select id="shareExpires"><option value="86400">1 天</option><option value="604800" selected>7 天</option><option value="2592000">30 天</option><option value="31536000">365 天</option></select></div>' +
      '<div><label for="shareSingle">使用次数</label><select id="shareSingle"><option value="0">可多次使用</option><option value="1">一次性</option></select></div>' +
      '<button type="submit">生成分享码</button>' +
      '</form>' + createdHtml +
      '<div class="table-wrap mt"><table><thead><tr><th>前缀</th><th>状态</th><th>使用次数</th><th>创建时间</th><th>过期时间</th><th>操作</th></tr></thead><tbody>' +
      (rows || '<tr><td colspan="6" class="empty">暂无分享码</td></tr>') + '</tbody></table></div>' +
      '<div class="sep"></div>' +
      '<form id="shareJoinForm" class="form-inline">' +
      '<div><label for="shareJoinCode">使用分享码加入好友</label><input id="shareJoinCode" type="password" autocomplete="off" placeholder="GS1-…" required></div>' +
      '<button type="submit">加入好友</button>' +
      '</form></div>';
  }

  function friendsPanelHtml() {
    var friendRows = (friendsState.friends || []).map(function (friend) {
      return '<tr><td>' + esc(friend.username || '—') + '</td><td class="mono">' + esc(friend.accountId || '—') + '</td>' +
        '<td>' + esc(friend.source || '—') + '</td><td>' + esc(fmtTime(friend.createdAt)) + '</td>' +
        '<td class="actions"><div class="btn-row">' +
        '<button type="button" class="secondary small" data-action="friend-devices" data-id="' + esc(friend.friendId || '') + '" data-name="' + esc(friend.username || '') + '">查看设备 / 请求信任</button>' +
        '<button type="button" class="danger small" data-action="friend-remove" data-id="' + esc(friend.friendId || '') + '">解除好友</button>' +
        '</div></td></tr>';
    }).join('');
    var incomingRows = (friendsState.incoming || []).map(function (req) {
      var actions = req.status === 'pending'
        ? '<button type="button" class="small" data-action="friend-respond" data-id="' + esc(req.requestId || '') + '" data-accept="1">同意</button>' +
          '<button type="button" class="ghost small" data-action="friend-respond" data-id="' + esc(req.requestId || '') + '" data-accept="0">拒绝</button>'
        : '—';
      return '<tr><td>' + esc(req.fromUsername || '—') + '<div class="muted small mono">' + esc(req.fromDeviceName || '') + ' · ' + esc(req.fromDevicePublicKey || '') + '</div></td>' +
        '<td>' + esc(req.status || '—') + '</td><td>' + esc(fmtTime(req.createdAt)) + '</td><td>' + esc(fmtTime(req.expiresAt)) + '</td>' +
        '<td class="actions"><div class="btn-row">' + actions + '</div></td></tr>';
    }).join('');
    var outgoingRows = (friendsState.outgoing || []).map(function (req) {
      return '<tr><td class="mono">' + esc(req.toAccountId || '—') + '</td><td>' + esc(req.status || '—') + '</td>' +
        '<td>' + esc(fmtTime(req.createdAt)) + '</td><td>' + esc(fmtTime(req.expiresAt)) + '</td></tr>';
    }).join('');
    return '<div class="panel"><div class="panel-head"><h3>好友</h3><span class="muted small">输入对方激活 Key 发送好友申请</span></div>' +
      '<form id="friendRequestForm" class="form-inline">' +
      '<div><label for="friendTargetKey">对方激活 Key</label><input id="friendTargetKey" type="password" autocomplete="off" placeholder="GX1-…" required></div>' +
      '<button type="submit">发送好友申请</button>' +
      '</form>' +
      '<div class="table-wrap mt"><table><thead><tr><th>用户名</th><th>账号 ID</th><th>来源</th><th>创建时间</th><th>操作</th></tr></thead><tbody>' +
      (friendRows || '<tr><td colspan="5" class="empty">还没有好友</td></tr>') + '</tbody></table></div>' +
      '</div>' +
      '<div class="panel"><div class="panel-head"><h3>好友申请</h3></div>' +
      '<h3>收到的申请</h3><div class="table-wrap"><table><thead><tr><th>申请人 / 设备</th><th>状态</th><th>创建时间</th><th>过期时间</th><th>操作</th></tr></thead><tbody>' +
      (incomingRows || '<tr><td colspan="5" class="empty">暂无收到的申请</td></tr>') + '</tbody></table></div>' +
      '<h3 class="mt">发出的申请</h3><div class="table-wrap"><table><thead><tr><th>目标账号 ID</th><th>状态</th><th>创建时间</th><th>过期时间</th></tr></thead><tbody>' +
      (outgoingRows || '<tr><td colspan="4" class="empty">暂无发出的申请</td></tr>') + '</tbody></table></div></div>';
  }

  function trustPanelHtml() {
    var pendingRows = (trustState.pending || []).map(function (req) {
      var actions = req.status === 'pending'
        ? '<div class="btn-row">' +
          '<button type="button" class="small" data-action="trust-respond" data-id="' + esc(req.requestId || '') + '" data-decision="accept">接受并信任</button>' +
          '<button type="button" class="secondary small" data-action="trust-respond" data-id="' + esc(req.requestId || '') + '" data-decision="accept_once">接受一次</button>' +
          '<button type="button" class="ghost small" data-action="trust-respond" data-id="' + esc(req.requestId || '') + '" data-decision="reject">拒绝</button>' +
          '<button type="button" class="danger small" data-action="trust-respond" data-id="' + esc(req.requestId || '') + '" data-decision="block">拉黑</button>' +
          '</div>'
        : '—';
      return '<tr><td class="wrap">' + esc(req.fromDeviceName || '未知设备') + '<div class="muted small">' + esc(req.fromUsername || '') + ' · <span class="mono">' + esc(req.fromDeviceKey || '') + '</span></div>' +
        (req.note ? '<div class="small">备注：' + esc(req.note) + '</div>' : '') + '</td>' +
        '<td>' + esc(req.status || '—') + '</td><td>' + esc(fmtTime(req.createdAt)) + '</td><td class="actions">' + actions + '</td></tr>';
    }).join('');
    var outgoingRows = (trustState.outgoing || []).map(function (req) {
      return '<tr><td class="wrap">' + esc(req.toDeviceName || '未知设备') + '<div class="muted small mono">' + esc(req.toDeviceKey || '') + '</div></td>' +
        '<td>' + esc(req.status || '—') + '</td><td>' + esc(fmtTime(req.createdAt)) + '</td>' +
        '<td class="actions">' + (req.status === 'pending' ? '<button type="button" class="ghost small" data-action="trust-cancel" data-id="' + esc(req.requestId || '') + '">取消</button>' : '—') + '</td></tr>';
    }).join('');
    return '<div class="panel"><div class="panel-head"><h3>待处理的信任请求</h3></div>' +
      '<div class="table-wrap"><table><thead><tr><th>来源设备 / 账号</th><th>状态</th><th>创建时间</th><th>操作</th></tr></thead><tbody>' +
      (pendingRows || '<tr><td colspan="4" class="empty">暂无待处理的信任请求</td></tr>') + '</tbody></table></div></div>' +
      '<div class="panel"><div class="panel-head"><h3>已发出的信任请求</h3></div>' +
      '<div class="table-wrap"><table><thead><tr><th>目标设备</th><th>状态</th><th>创建时间</th><th>操作</th></tr></thead><tbody>' +
      (outgoingRows || '<tr><td colspan="4" class="empty">暂无发出的信任请求</td></tr>') + '</tbody></table></div></div>';
  }

  async function loadFriendsData() {
    var dataPanel = $('friendsData');
    if (!dataPanel) return;
    try {
      var result = await api('/api/friends');
      friendsState = { friends: result.friends || [], incoming: result.incoming || [], outgoing: result.outgoing || [] };
    } catch (err) {
      dataPanel.innerHTML = '<div class="panel"><div class="error">' + esc(err.message) + '</div></div>';
      return;
    }
    try { var shares = await api('/api/shares'); shareState = shares.shares || []; } catch (_) { shareState = []; }
    try { var trust = await api('/api/trust'); trustState = { pending: trust.pending || [], outgoing: trust.outgoing || [] }; } catch (_) { trustState = { pending: [], outgoing: [] }; }
    dataPanel.innerHTML = friendsPanelHtml() + sharePanelHtml() + trustPanelHtml();
    bindSubmit('friendRequestForm', async function () {
      var input = $('friendTargetKey');
      var key = input ? input.value.trim() : '';
      if (input) input.value = '';
      if (!key) throw new Error('请输入对方激活 Key');
      await api('/api/friends/request', { method: 'POST', body: { targetKey: key } });
      toast('好友申请已发送');
      await loadFriendsData();
    });
    bindSubmit('shareCreateForm', async function () {
      var expires = Number($('shareExpires').value);
      var singleUse = $('shareSingle').value === '1';
      var created = await api('/api/shares/create', { method: 'POST', body: { expiresInSeconds: expires, singleUse: singleUse } });
      lastCreatedShare = { code: created.code, shareId: created.shareId, expiresAt: created.expiresAt, singleUse: created.singleUse };
      toast('分享码已创建，明文只显示一次');
      await loadFriendsData();
    });
    bindSubmit('shareJoinForm', async function () {
      var input = $('shareJoinCode');
      var code = input ? input.value.trim() : '';
      if (input) input.value = '';
      if (!code) throw new Error('请输入分享码');
      await api('/api/shares/join', { method: 'POST', body: { code: code } });
      toast('已通过分享码加入好友');
      await loadFriendsData();
    });
  }

  async function loadFriends() {
    var page = $('friendsPage');
    if (!page) return;
    page.innerHTML = '<div class="panel">正在读取账号状态…</div>';
    var status = null;
    try {
      status = await api('/api/account/status');
    } catch (err) {
      page.innerHTML = '<div class="panel"><div class="error">' + esc(err.message) + '</div></div>';
      return;
    }
    var activated = !!status.activated;
    page.innerHTML = accountPanelHtml(status) +
      '<div id="friendsData" class="stack">' +
      (activated ? '<div class="panel">正在读取好友、分享码与信任请求…</div>' : '<div class="panel muted">激活账号后可管理好友、分享码与信任请求。</div>') +
      '</div>';
    bindSubmit('activateForm', async function () {
      var input = $('activationKey');
      var key = input ? input.value.trim() : '';
      if (input) input.value = '';
      if (!key) throw new Error('请输入激活 Key');
      try {
        await api('/api/account/activate', { method: 'POST', body: { key: key } });
      } catch (err) {
        throw new Error(err && err.message ? err.message : String(err));
      }
      toast('设备已激活');
      await loadFriends();
    });
    if (activated) await loadFriendsData();
  }

  async function openFriendDevices(friendId, friendName) {
    if (!friendId) return;
    showModalHtml('<div class="modal-head"><h3>好友设备</h3><button type="button" class="ghost small" data-action="modal-close">关闭</button></div><div class="muted">正在读取设备…</div>');
    try {
      var data = await api('/api/friends/devices?' + encodeQuery({ friendId: friendId }));
      var devices = data.devices || [];
      var rows = devices.map(function (device) {
        var key = device.publicKey || '';
        return '<tr><td>' + esc(device.name || '未命名') + '<div class="muted small mono">' + esc(key) + '</div></td>' +
          '<td>' + esc(fmtTime(device.lastSeenAt)) + '</td>' +
          '<td class="actions"><button type="button" class="secondary small" data-action="trust-request-key" data-key="' + esc(key) + '" data-name="' + esc(device.name || '') + '">请求信任</button></td></tr>';
      }).join('');
      showModalHtml('<div class="modal-head"><h3>好友设备 · ' + esc(friendName || '') + '</h3><button type="button" class="ghost small" data-action="modal-close">关闭</button></div>' +
        '<p class="note">向好友设备发送信任请求；对方在本机或 Web 端“接受并信任”后，双方核心建立信任。</p>' +
        '<div class="table-wrap"><table><thead><tr><th>设备 / 公钥</th><th>最后在线</th><th>操作</th></tr></thead><tbody>' +
        (rows || '<tr><td colspan="3" class="empty">该好友暂无可见设备</td></tr>') + '</tbody></table></div>');
    } catch (err) {
      showModalHtml('<div class="modal-head"><h3>好友设备</h3><button type="button" class="ghost small" data-action="modal-close">关闭</button></div><div class="error">' + esc(err.message) + '</div>');
    }
  }

  // ---------------- services ----------------

  function renderServices(data) {
    var page = $('servicesPage');
    if (!page) return;
    var published = data.published || [];
    var active = data.active || [];
    var blocked = data.blockedAddresses || [];
    var publishedRows = published.map(function (item) {
      return '<tr><td class="wrap mono">' + esc(item.name || '—') + '</td><td class="wrap mono">' + esc(item.laddr || '—') + '</td>' +
        '<td>' + esc(String(item.proto || '').toUpperCase()) + '</td><td class="wrap">' + esc(item.notice || '—') + '</td>' +
        '<td class="actions"><button type="button" class="danger small" data-action="service-delete" data-name="' + esc(item.name || '') + '">删除</button></td></tr>';
    }).join('');
    var activeRows = active.map(function (item) {
      var infoName = item.targetName || item.name || '';
      var label = item.master ? '本机访问映射' : '远端访问';
      return '<tr><td class="wrap mono">' + esc(item.name || '—') + '</td><td>' + esc(label) + '</td>' +
        '<td class="wrap mono">' + esc(item.targetName || '—') + '</td><td class="wrap mono">' + esc(item.laddr || '—') + '</td>' +
        '<td class="wrap mono">' + esc(item.raddr || '—') + '</td><td>' + esc(String(item.proto || '').toUpperCase()) + '</td>' +
        '<td class="actions"><button type="button" class="danger small" data-action="service-stop" data-info="' + esc(infoName) + '" data-forward="' + esc(item.name || '') + '">停止</button></td></tr>';
    }).join('');
    page.innerHTML =
      '<div class="panel"><div class="panel-head"><h3>发布本机服务</h3><span class="muted small">发布后其他已授权设备可访问</span></div>' +
      '<form id="publishForm" class="form-grid">' +
      '<div><label for="publishIP">目标 IP</label><input id="publishIP" value="127.0.0.1" placeholder="127.0.0.1" required></div>' +
      '<div><label for="publishProto">协议</label><select id="publishProto"><option value="tcp">TCP</option><option value="udp">UDP</option></select></div>' +
      '<div><label for="publishPorts">端口（多个用 | 或逗号分隔）</label><input id="publishPorts" placeholder="8080" required></div>' +
      '<div><label for="publishNotice">备注（可选）</label><input id="publishNotice" placeholder="例如：NAS 管理页面"></div>' +
      '<div><button type="submit">发布服务</button></div>' +
      '</form>' +
      '<div class="table-wrap mt"><table><thead><tr><th>服务名称</th><th>目标地址</th><th>协议</th><th>备注</th><th>操作</th></tr></thead><tbody>' +
      (publishedRows || '<tr><td colspan="5" class="empty">暂无已发布服务</td></tr>') + '</tbody></table></div></div>' +
      '<div class="panel"><div class="panel-head"><h3>活跃转发与访问映射</h3></div>' +
      '<div class="table-wrap"><table><thead><tr><th>名称</th><th>类型</th><th>目标设备</th><th>目标地址</th><th>本机地址</th><th>协议</th><th>操作</th></tr></thead><tbody>' +
      (activeRows || '<tr><td colspan="7" class="empty">暂无活跃转发</td></tr>') + '</tbody></table></div>' +
      '<div class="sep"></div>' +
      '<h3>创建本机访问映射</h3>' +
      '<form id="openForwardForm" class="form-grid">' +
      '<div><label for="openTarget">目标设备名称或公钥</label><input id="openTarget" required></div>' +
      '<div><label for="openForwardName">远端服务名称</label><input id="openForwardName" placeholder="例如 tcp:127.0.0.1:8080" required></div>' +
      '<div><label for="openListen">本机监听地址</label><input id="openListen" value="127.0.0.1:8080" required></div>' +
      '<div><button type="submit">创建映射</button></div>' +
      '</form></div>' +
      '<div class="panel"><div class="panel-head"><h3>转发目标黑名单</h3><span class="muted small">硬限制，逐设备授权规则不能绕过</span></div>' +
      '<form id="blockedForm" class="form-inline">' +
      '<div><label for="blockedAddresses">IP 或 CIDR，逗号/换行分隔（留空清空）</label><input id="blockedAddresses" value="' + esc(blocked.join(', ')) + '" placeholder="例如 127.0.0.0/8, 10.0.0.1"></div>' +
      '<button type="submit">保存黑名单</button>' +
      '</form></div>';
    bindSubmit('publishForm', async function () {
      var ip = $('publishIP').value.trim();
      var proto = $('publishProto').value;
      var ports = $('publishPorts').value.trim();
      var notice = $('publishNotice').value.trim();
      await api('/api/services/publish', { method: 'POST', body: { ip: ip, proto: proto, ports: ports, notice: notice } });
      toast('服务已发布');
      await loadServices();
    });
    bindSubmit('openForwardForm', async function () {
      var targetName = $('openTarget').value.trim();
      var forwardName = $('openForwardName').value.trim();
      var listenAddr = $('openListen').value.trim();
      await api('/api/services/open', { method: 'POST', body: { targetName: targetName, forwardName: forwardName, listenAddr: listenAddr } });
      toast('已创建本机访问映射');
      await loadServices();
    });
    bindSubmit('blockedForm', async function () {
      var raw = $('blockedAddresses').value || '';
      var addresses = raw.split(/[\s,，]+/).map(function (s) { return s.trim(); }).filter(function (s) { return s !== ''; });
      await api('/api/services/blocked-addresses', { method: 'POST', body: { addresses: addresses } });
      toast('转发目标黑名单已更新');
      await loadServices();
    });
  }

  async function loadServices() {
    var page = $('servicesPage');
    if (page) page.innerHTML = '<div class="panel">正在读取服务与转发…</div>';
    try {
      var data = await api('/api/services');
      renderServices(data);
    } catch (err) {
      if (!page) return;
      page.innerHTML = '<div class="panel"><div class="error">' + esc(err.message) + '</div></div>';
    }
  }

  // ---------------- settings ----------------

  function coreAutostartPanelHtml(data) {
    var a = data.coreAutostart || {};
    if (!a.supported) {
      return '<div class="panel"><div class="panel-head"><h3>核心开机自启（systemd 用户服务）</h3>' + badge('仅 Linux 支持', 'warn') + '</div>' +
        '<p class="note">' + esc(a.error || '核心开机自启仅支持 Linux') + '</p></div>';
    }
    var unitBadge = a.unitExists ? badge('已安装 gullix-core.service', 'ok') : badge('未安装 gullix-core.service', 'bad');
    var enabledBadge = a.enabled ? badge('开机自启已启用', 'ok') : badge('开机自启未启用', '');
    var stateText = a.activeState || 'unknown';
    var stateClass = stateText === 'active' ? 'ok' : (stateText === 'activating' ? 'warn' : (stateText === 'failed' ? 'bad' : ''));
    var lingerBadge = !a.lingerKnown ? badge('linger 状态未知', 'warn') : (a.lingerEnabled ? badge('linger 已启用', 'ok') : badge('linger 未启用', 'warn'));
    var managed = a.systemdManaged ? '由 systemd 管理' : (a.managedByWeb ? '由 Web 独立启动' : (a.coreReachable ? '外部/已附加' : '未运行'));
    var actionBtn = a.enabled
      ? '<button type="button" class="ghost" data-action="settings-core-autostart-off">关闭核心开机自启</button>'
      : '<button type="button" data-action="settings-core-autostart-on">开启核心开机自启</button>';
    var warningHtml = a.warning ? '<div class="banner">' + esc(a.warning) + '</div>' : '';
    return '<div class="panel"><div class="panel-head"><h3>核心开机自启（systemd 用户服务）</h3><div class="btn-row">' + unitBadge + enabledBadge + '</div></div>' +
      warningHtml +
      '<div class="kv">' +
      '<div class="k">用户服务</div><div class="v"><code>' + esc(a.unitName || 'gullix-core.service') + '</code>' + (a.unitExists ? '' : '（未找到）') + '</div>' +
      '<div class="k">开机自启</div><div class="v">' + (a.enabled ? '已启用（enabled）' : '未启用（disabled）') + ' · 单元文件状态 <span class="mono">' + esc(a.unitFileState || '—') + '</span></div>' +
      '<div class="k">当前单元状态</div><div class="v">' + badge(stateText, stateClass) + (a.subState ? ' <span class="muted small">' + esc(a.subState) + '</span>' : '') + (a.mainPid ? ' · MainPID ' + esc(a.mainPid) : '') + '</div>' +
      '<div class="k">托管 / 附加</div><div class="v">' + esc(managed) + ' · 核心控制接口 ' + badge(a.coreReachable ? '可连接' : '不可连接', a.coreReachable ? 'ok' : 'bad') + '</div>' +
      '<div class="k">linger</div><div class="v">' + lingerBadge + ' <span class="muted small">用户 ' + esc(a.lingerUser || '—') + '；未登录时开机自启需要 linger</span></div>' +
      '</div>' +
      '<div class="sep"></div>' +
      '<div class="btn-row">' + actionBtn + '<span class="muted small">开启会 enable 并启动 gullix-core.service；关闭仅取消开机自启，不停止当前核心；停止当前核心请使用概览页“停止核心”。</span></div>' +
      '<p class="note">开启后，用户登录/系统启动（需 <code>loginctl enable-linger ' + esc(a.lingerUser || '$USER') + '</code>）时由 systemd 启动 <code>gullix-core.service</code>。开启时 Web 启动只等待/附加已有核心，不重复启动；关闭后 Web 服务启动时也不会自动拉起核心（需在概览页手动点击“启动核心”，且不会自动重新 enable）。停止/重启核心时若 unit 由 systemd 托管，优先通过 <code>systemctl --user</code> 操作。</p>' +
      '</div>';
  }

  function routeStateLabel(state) {
    var labels = {
      installed: '已安装', denied: '未授权', disabled: '自动路由已关闭', conflict: '冲突',
      error: '安装失败', tun_inactive: 'TUN 未开启', peer_offline: '对端离线'
    };
    return labels[state] || state || '';
  }

  function routesPanelHtml(routeData) {
    var data = routeData || {};
    var settings = data.settings || {};
    routeSettingsState.sharedLans = Array.isArray(settings.sharedLans) ? settings.sharedLans.slice() : [];
    routeSettingsState.autoRoute = settings.autoRoute !== false;
    var shared = routeSettingsState.sharedLans;
    var sharedHtml = shared.length ? shared.map(function (cidr) {
      return '<div class="rule-item"><span class="mono">' + esc(cidr) + '</span>' +
        '<button type="button" class="danger small" data-action="routes-shared-remove" data-cidr="' + esc(cidr) + '">移除</button></div>';
    }).join('') : '<div class="empty">尚未配置共享局域网网段（仅 OpenWrt/Linux 网关需要）</div>';
    var routes = Array.isArray(data.routes) ? data.routes : [];
    var rows = routes.length ? routes.map(function (r) {
      var status = routeStateLabel(r.state) + (r.installed ? ' · 已安装' : ' · 未安装');
      return '<tr><td>' + esc(r.peerName || '—') + '<div class="muted small mono">' + esc(shortKey(r.publicKey || '')) + '</div></td>' +
        '<td class="mono">' + esc(r.network || '') + '</td>' +
        '<td>' + esc(status) + (r.detail ? '<div class="muted small">' + esc(r.detail) + '</div>' : '') + '</td>' +
        '<td class="mono">' + esc(r.gatewayIp || '—') + '</td><td class="mono">' + esc(r.interface || '—') + '</td></tr>';
    }).join('') : '<tr><td colspan="5" class="empty">暂无对端共享路由状态（需对端开启 TUN 并通告共享网段）</td></tr>';
    var errorHtml = data.__error ? '<div class="error">' + esc(data.__error) + '</div>' : '';
    return '<div class="panel"><div class="panel-head"><h3>局域网网关与自动路由</h3>' +
      badge(data.tunActive ? 'TUN 已开启' : 'TUN 未开启', data.tunActive ? 'ok' : '') + '</div>' +
      '<p class="note">网关共享网段通过已认证的节点通道通告给已授权 TUN 对端；客户端自动将授权网段安装为经对端 TUN 的 OS 路由。自动路由总开关默认开启；关闭后保留手动 client-route.sh / route 命令方式。不做默认路由/WAN 出口。</p>' +
      '<div class="switch-row"><div><div class="title">自动添加对端局域网路由</div><div class="desc">同账号设备默认接受（可逐网段关闭）；跨账号/手动信任设备默认拒绝，需在设备权限中逐网段允许；撤销权限、TUN 关闭或对端离线时自动清理。</div></div>' +
      '<div class="btn-row"><input type="checkbox" id="routeAuto"' + (routeSettingsState.autoRoute ? ' checked' : '') + '><button type="button" class="secondary small" data-action="routes-save-auto">保存开关</button></div></div>' +
      '<div class="sep"></div><h4>共享局域网网段（最多 8 个，仅网关需要）</h4>' +
      '<p class="note">写入核心数据目录 <code>config/gateway-settings.json</code>。OpenWrt 防火墙（nft）仍按安装脚本的单一 <code>--lan-cidr</code> 放行；更改后请用 <code>sh install.sh --gateway --lan-cidr ...</code> 同步防火墙并重新加载。修改保存后立即向当前在线且已开启 TUN 的对端重新通告/撤回。</p>' +
      '<div class="rule-list">' + sharedHtml + '</div>' +
      '<div class="form-inline"><div><label for="routeSharedInput">添加共享 LAN CIDR（例如 192.168.2.0/24）</label><input id="routeSharedInput" placeholder="192.168.2.0/24"></div>' +
      '<button type="button" data-action="routes-shared-add">添加并保存</button></div>' +
      '<div class="sep"></div><h4>对端共享路由状态</h4>' +
      '<div class="btn-row"><button type="button" class="secondary small" data-action="routes-retry">刷新并重新通告</button></div>' +
      '<div class="table-wrap mt"><table><thead><tr><th>对端</th><th>网段</th><th>状态</th><th>网关虚拟 IP</th><th>接口</th></tr></thead><tbody>' + rows + '</tbody></table></div>' +
      errorHtml + '</div>';
  }

  function renderSettings(data, routeData) {
    var page = $('settingsPage');
    if (!page) return;
    var accountUrl = data.accountServiceURL || {};
    var lighthouses = data.lighthouses || [];
    var lighthouseRows = lighthouses.map(function (lh) {
      return '<tr><td>' + esc(lh.name || '—') + '</td><td class="wrap mono">' + esc(lh.publicKey || '') + '</td>' +
        '<td class="actions"><button type="button" class="danger small" data-action="settings-remove-lighthouse" data-key="' + esc(lh.publicKey || '') + '">移除</button></td></tr>';
    }).join('');
    page.innerHTML =
      coreAutostartPanelHtml(data) +
      '<div class="panel"><div class="panel-head"><h3>核心与连接设置</h3>' + badge(data.coreReachable ? '核心在线' : '核心离线', data.coreReachable ? 'ok' : 'bad') + '</div>' +
      '<div class="switch-row"><div><div class="title">TUN 组网开关</div><div class="desc">通过核心 UpdateConfig 修改 TUN 开关；实际建立 TUN 网卡可能需要以有权限的用户运行核心。</div></div>' +
      '<div class="btn-row"><input type="checkbox" id="settingTun"' + (data.tunOn ? ' checked' : '') + (!data.coreReachable ? ' disabled' : '') + '><button type="button" class="secondary small" data-action="settings-save-tun"' + (!data.coreReachable ? ' disabled' : '') + '>保存 TUN</button></div></div>' +
      '<div class="switch-row"><div><div class="title">同账号设备自动连接</div><div class="desc">写入 config/auto-connect-same-account（on/off）；关闭后核心停止自动连接同账号设备。</div></div>' +
      '<div class="btn-row"><input type="checkbox" id="settingAutoConnect"' + (data.autoConnectSameAccount ? ' checked' : '') + '><button type="button" class="secondary small" data-action="settings-save-auto-connect">保存自动连接</button></div></div>' +
      '</div>' +
      routesPanelHtml(routeData) +
      '<div class="panel"><div class="panel-head"><h3>账号服务地址</h3></div>' +
      '<p class="note">同步到数据目录 <code>config/account-service-url</code> 与 <code>config/gullix-core.env</code>（systemd 生成的 <code>gullix-core.service</code> 可通过 EnvironmentFile 读取），并注入 <code>gullix-init</code> 与之后由 Web 启动的核心进程的 <code>GULLIX_PORTAL_URL</code> 环境变量。仅支持 HTTPS；HTTP 仅允许本机回环开发地址。</p>' +
      '<div class="form-inline"><div><label for="settingAccountURL">自定义账号服务地址（留空恢复默认/环境变量）</label><input id="settingAccountURL" value="' + esc(accountUrl.custom || '') + '" placeholder="https://portal.example.com"></div>' +
      '<button type="button" data-action="settings-save-account-url">保存地址</button><button type="button" class="ghost" data-action="settings-clear-account-url">清除自定义</button></div>' +
      '<p class="note">当前生效地址：<span class="mono">' + esc(accountUrl.effective || '—') + '</span>；已运行的核心需要重启核心后才会使用新的账号服务地址。</p></div>' +
      '<div class="panel"><div class="panel-head"><h3>自定义灯塔</h3><span class="muted small">手动配置范围：写入核心信任并立即发起连接；不含自动目录发现、延迟探测或托管中继配置</span></div>' +
      '<form id="lighthouseForm" class="form-grid">' +
      '<div><label for="lhAddress">灯塔地址 host:port</label><input id="lhAddress" placeholder="lighthouse.example.com:5504" required></div>' +
      '<div><label for="lhPublicKey">灯塔公钥（64 位十六进制）</label><input id="lhPublicKey" required></div>' +
      '<div><label for="lhName">灯塔名称</label><input id="lhName" placeholder="我的灯塔" required></div>' +
      '<div><button type="submit">添加灯塔</button></div>' +
      '</form>' +
      '<div class="table-wrap mt"><table><thead><tr><th>名称</th><th>公钥</th><th>操作</th></tr></thead><tbody>' +
      (lighthouseRows || '<tr><td colspan="3" class="empty">暂无自定义灯塔</td></tr>') + '</tbody></table></div></div>' +
      '<div class="panel"><div class="panel-head"><h3>systemd 与运行提示</h3></div>' +
      '<div class="kv">' +
      '<div class="k">用户服务</div><div class="v"><code>systemctl --user status gullix-core.service</code><br><code>systemctl --user status gullix-web.service</code></div>' +
      '<div class="k">日志</div><div class="v"><code>journalctl --user -u gullix-web -f</code>；核心日志位于数据目录 <code>logs/core.log</code></div>' +
      '<div class="k">管理员口令</div><div class="v">由环境变量 <code>GULLIX_WEB_PASSWORD</code> 或数据目录 <code>config/web-admin-password</code>（建议权限 600）提供；页面不会显示或回传口令。</div>' +
      '<div class="k">开机自启</div><div class="v">使用安装脚本 <code>install.sh --service --name NODE</code> 生成用户级 <code>gullix-core.service</code> 与 <code>gullix-web.service</code>；需要未登录也运行时可执行 <code>loginctl enable-linger $USER</code>。</div>' +
      '<div class="k">远程访问</div><div class="v">默认仅监听 <code>127.0.0.1:8787</code>。推荐使用 SSH 隧道或 HTTPS 反向代理（Nginx/Caddy）；如直接绑定非回环地址必须显式加 <code>--allow-remote</code> 并自行承担明文暴露风险。</div>' +
      '</div></div>';
    bindSubmit('lighthouseForm', async function () {
      var address = $('lhAddress').value.trim();
      var publicKey = $('lhPublicKey').value.trim();
      var name = $('lhName').value.trim();
      await api('/api/settings/lighthouse', { method: 'POST', body: { address: address, publicKey: publicKey, name: name } });
      toast('自定义灯塔已保存');
      await loadSettings();
    });
  }

  async function loadSettings() {
    var page = $('settingsPage');
    if (page) page.innerHTML = '<div class="panel">正在读取设置…</div>';
    try {
      var results = await Promise.all([
        api('/api/settings'),
        api('/api/routes').catch(function (routeErr) { return { __error: routeErr && routeErr.message ? routeErr.message : String(routeErr) }; })
      ]);
      renderSettings(results[0], results[1]);
    } catch (err) {
      if (!page) return;
      page.innerHTML = '<div class="panel"><div class="error">' + esc(err.message) + '</div></div>';
    }
  }

  // ---------------- logs / activity ----------------

  function renderLogs() {
    var page = $('logsPage');
    if (!page) return;
    var activityRows = (logsState.activity || []).map(function (entry) {
      return '<tr><td>' + esc(fmtTime(entry.time)) + '</td><td>' + esc(entry.action) + '</td><td class="wrap mono">' + esc(entry.target || '—') + '</td>' +
        '<td>' + esc(entry.result || '—') + '</td><td class="wrap">' + esc(entry.detail || '—') + '</td><td>' + esc(entry.ip || '—') + '</td></tr>';
    }).join('');
    page.innerHTML =
      '<div class="panel"><div class="panel-head"><h3>核心日志</h3><span class="muted small">数据目录 logs/core.log（末尾 200 行，已脱敏）</span></div>' +
      '<pre class="log">' + esc((logsState.core || []).join('\n') || '暂无核心日志') + '</pre></div>' +
      '<div class="panel"><div class="panel-head"><h3>Web 启动核心日志</h3><span class="muted small">数据目录 logs/web-core.log（末尾 100 行）</span></div>' +
      '<pre class="log">' + esc((logsState.web || []).join('\n') || '暂无日志') + '</pre></div>' +
      '<div class="panel"><div class="panel-head"><h3>活动记录</h3><span class="muted small">最近 100 条管理操作（不含口令、Key、token 或完整分享码）</span></div>' +
      '<div class="table-wrap"><table><thead><tr><th>时间</th><th>操作</th><th>目标</th><th>结果</th><th>详情</th><th>来源 IP</th></tr></thead><tbody>' +
      (activityRows || '<tr><td colspan="6" class="empty">暂无活动记录</td></tr>') + '</tbody></table></div></div>';
  }

  async function loadLogs() {
    var page = $('logsPage');
    if (page) page.innerHTML = '<div class="panel">正在读取日志与活动…</div>';
    try {
      var results = await Promise.all([
        api('/api/logs?' + encodeQuery({ source: 'core', lines: '200' })),
        api('/api/logs?' + encodeQuery({ source: 'web', lines: '100' })),
        api('/api/activity?' + encodeQuery({ limit: '100' }))
      ]);
      logsState = {
        core: results[0].lines || [],
        web: results[1].lines || [],
        activity: results[2].activity || []
      };
      renderLogs();
    } catch (err) {
      if (!page) return;
      page.innerHTML = '<div class="panel"><div class="error">' + esc(err.message) + '</div></div>';
    }
  }

  // ---------------- action dispatch ----------------

  async function handleAction(action, target) {
    switch (action) {
      case 'modal-close':
        closeModal();
        return;
      case 'core-start':
        await api('/api/core/start', { method: 'POST', body: {} });
        toast('核心已启动');
        await loadOverview();
        return;
      case 'core-stop':
        if (!requireConfirm('确定停止核心？将释放现有连接、转发与 TUN，Web 管理界面保持运行。')) return;
        await api('/api/core/stop', { method: 'POST', body: {} });
        toast('核心已停止，Web 管理界面保持运行');
        await loadOverview();
        return;
      case 'core-restart':
        if (!requireConfirm('确定重启核心？现有连接、转发与 TUN 将短暂中断。')) return;
        await api('/api/core/restart', { method: 'POST', body: {} });
        toast('核心已重启');
        await loadOverview();
        return;
      case 'device-permission':
        await openPermissions(target.dataset.key, target.dataset.name || '');
        return;
      case 'perm-add-rule':
        await addPermissionRule();
        return;
      case 'perm-delete-rule':
        await deletePermissionRule(Number(target.dataset.index));
        return;
      case 'device-disconnect':
        if (!requireConfirm('确定断开设备 ' + target.dataset.name + ' 的连接？')) return;
        await api('/api/devices/disconnect', { method: 'POST', body: { name: target.dataset.name } });
        toast('已断开设备');
        await loadDevices();
        return;
      case 'device-reconnect':
        await api('/api/devices/reconnect', { method: 'POST', body: { name: target.dataset.name } });
        toast('已发起重连');
        await loadDevices();
        return;
      case 'device-remove':
        if (!requireConfirm('确定断开并移除设备 ' + target.dataset.name + '？')) return;
        await api('/api/devices/remove', { method: 'POST', body: { name: target.dataset.name } });
        toast('设备已移除');
        await loadDevices();
        return;
      case 'device-trust': {
        var key = target.dataset.key || '';
        if (!key) return;
        if (target.dataset.remove === '1') {
          if (!requireConfirm('确定移除该设备的信任？')) return;
          await api('/api/devices/trust', { method: 'POST', body: { publicKey: key, remove: true } });
        } else {
          var label = window.prompt('信任备注（可选）', target.dataset.name || '');
          if (label === null) return;
          await api('/api/devices/trust', { method: 'POST', body: { publicKey: key, label: label, remove: false } });
        }
        toast('信任设置已更新');
        await loadDevices();
        return;
      }
      case 'device-block': {
        var blockKey = target.dataset.key || '';
        if (!blockKey) return;
        if (target.dataset.remove === '1') {
          if (!requireConfirm('确定解除对该设备的屏蔽？')) return;
          await api('/api/devices/block', { method: 'POST', body: { publicKey: blockKey, remove: true } });
        } else {
          var blockLabel = window.prompt('黑名单备注（可选）', '');
          if (blockLabel === null) return;
          if (!requireConfirm('确定将该设备加入永久黑名单？')) return;
          await api('/api/devices/block', { method: 'POST', body: { publicKey: blockKey, label: blockLabel, remove: false, temporary: false } });
        }
        toast('屏蔽设置已更新');
        await loadDevices();
        return;
      }
      case 'account-check':
        await api('/api/account/check', { method: 'POST', body: {} });
        toast('账号状态验证成功');
        await loadFriends();
        return;
      case 'account-unbind':
        if (!requireConfirm('确定解绑当前激活 Key？服务端设备 token 将失效，本机身份保留；操作失败时会保留本地激活凭据。')) return;
        await api('/api/account/unbind', { method: 'POST', body: {} });
        toast('已解绑当前激活 Key');
        await loadFriends();
        return;
      case 'friend-respond': {
        var accept = target.dataset.accept === '1';
        await api('/api/friends/respond', { method: 'POST', body: { requestId: target.dataset.id, accept: accept } });
        toast(accept ? '已同意好友申请' : '已拒绝好友申请');
        await loadFriendsData();
        return;
      }
      case 'friend-remove':
        if (!requireConfirm('确定解除该好友关系？')) return;
        await api('/api/friends/remove', { method: 'POST', body: { friendId: target.dataset.id } });
        toast('已解除好友关系');
        await loadFriendsData();
        return;
      case 'friend-devices':
        await openFriendDevices(target.dataset.id, target.dataset.name || '');
        return;
      case 'trust-request-key': {
        var targetKey = target.dataset.key || '';
        if (!targetKey) return;
        var note = window.prompt('信任请求备注（可选）', '');
        if (note === null) return;
        await api('/api/trust/request', { method: 'POST', body: { targetPublicKey: targetKey, note: note } });
        toast('信任请求已发送');
        return;
      }
      case 'trust-respond': {
        var decision = target.dataset.decision || '';
        if (decision === 'accept' && !requireConfirm('接受并信任该设备？将在本机核心写入设备信任并尝试连接。')) return;
        if (decision === 'block' && !requireConfirm('确定拉黑该设备？将同时拒绝后续好友/信任请求并写入本机核心屏蔽。')) return;
        var result = await api('/api/trust/respond', { method: 'POST', body: { requestId: target.dataset.id, decision: decision } });
        toast((result && result.message) || '信任请求已处理');
        await loadFriendsData();
        return;
      }
      case 'trust-cancel':
        await api('/api/trust/cancel', { method: 'POST', body: { requestId: target.dataset.id } });
        toast('已取消信任请求');
        await loadFriendsData();
        return;
      case 'share-revoke':
        if (!requireConfirm('确定吊销该分享码？吊销后无法再用于加入好友。')) return;
        await api('/api/shares/revoke', { method: 'POST', body: { shareId: target.dataset.id } });
        toast('分享码已吊销');
        await loadFriendsData();
        return;
      case 'share-hide-created':
        lastCreatedShare = null;
        await loadFriendsData();
        return;
      case 'share-copy':
        if (!lastCreatedShare || !lastCreatedShare.code) return;
        if (navigator.clipboard && navigator.clipboard.writeText) {
          try {
            await navigator.clipboard.writeText(lastCreatedShare.code);
            toast('分享码已复制');
          } catch (_) {
            toast('复制失败，请手动选择并保存', true);
          }
        } else {
          toast('当前浏览器不支持自动复制，请手动选择并保存', true);
        }
        return;
      case 'service-delete':
        if (!requireConfirm('确定删除已发布服务 ' + target.dataset.name + '？')) return;
        await api('/api/services/delete', { method: 'POST', body: { forwardName: target.dataset.name } });
        toast('已删除发布服务');
        await loadServices();
        return;
      case 'service-stop':
        if (!requireConfirm('确定停止转发/映射 ' + target.dataset.forward + '？')) return;
        await api('/api/services/stop', { method: 'POST', body: { infoName: target.dataset.info, forwardName: target.dataset.forward } });
        toast('已停止转发映射');
        await loadServices();
        return;
      case 'settings-core-autostart-on': {
        var onResp = await api('/api/settings/core-autostart', { method: 'POST', body: { enabled: true } });
        toast((onResp && onResp.message) || '已启用核心开机自启');
        await loadSettings();
        return;
      }
      case 'settings-core-autostart-off': {
        if (!requireConfirm('确定取消核心开机自启？当前运行中的核心不会被停止；如需停止请使用概览页“停止核心”。')) return;
        var offResp = await api('/api/settings/core-autostart', { method: 'POST', body: { enabled: false } });
        toast((offResp && offResp.message) || '已取消核心开机自启');
        await loadSettings();
        return;
      }
      case 'settings-save-tun': {
        var tunInput = $('settingTun');
        if (!tunInput) return;
        var tunResp = await api('/api/settings/tun', { method: 'POST', body: { enabled: !!tunInput.checked } });
        toast((tunResp && tunResp.message) || 'TUN 开关已更新');
        await loadSettings();
        return;
      }
      case 'settings-save-auto-connect': {
        var autoInput = $('settingAutoConnect');
        if (!autoInput) return;
        await api('/api/settings/auto-connect', { method: 'POST', body: { enabled: !!autoInput.checked } });
        toast('同账号自动连接设置已保存');
        await loadSettings();
        return;
      }
      case 'routes-save-auto': {
        var routeAutoInput = $('routeAuto');
        if (!routeAutoInput) return;
        var autoRouteResp = await api('/api/routes/settings', { method: 'POST', body: { sharedLans: routeSettingsState.sharedLans, autoRoute: !!routeAutoInput.checked } });
        toast((autoRouteResp && autoRouteResp.warning) || (autoRouteResp && autoRouteResp.message) || '自动路由开关已保存');
        await loadSettings();
        return;
      }
      case 'routes-shared-add': {
        var routeCidrInput = $('routeSharedInput');
        var newCidr = routeCidrInput ? routeCidrInput.value.trim() : '';
        if (!newCidr) { toast('请输入 IPv4 局域网 CIDR', true); return; }
        var nextLans = routeSettingsState.sharedLans.concat([newCidr]);
        var addRouteResp = await api('/api/routes/settings', { method: 'POST', body: { sharedLans: nextLans, autoRoute: routeSettingsState.autoRoute } });
        toast((addRouteResp && addRouteResp.warning) || (addRouteResp && addRouteResp.message) || '共享局域网网段已保存');
        await loadSettings();
        return;
      }
      case 'routes-shared-remove': {
        var removeCidr = target.dataset.cidr || '';
        if (!removeCidr) return;
        if (!requireConfirm('确定移除共享网段 ' + removeCidr + '？将立即撤回对端通告。')) return;
        var filteredLans = routeSettingsState.sharedLans.filter(function (item) { return item !== removeCidr; });
        var removeRouteResp = await api('/api/routes/settings', { method: 'POST', body: { sharedLans: filteredLans, autoRoute: routeSettingsState.autoRoute } });
        toast((removeRouteResp && removeRouteResp.warning) || (removeRouteResp && removeRouteResp.message) || '共享局域网网段已移除');
        await loadSettings();
        return;
      }
      case 'routes-retry': {
        var retryResp = await api('/api/routes/settings', { method: 'POST', body: { sharedLans: routeSettingsState.sharedLans, autoRoute: routeSettingsState.autoRoute } });
        toast((retryResp && retryResp.warning) || (retryResp && retryResp.message) || '路由状态已刷新并重新通告');
        await loadSettings();
        return;
      }
      case 'settings-save-account-url': {
        var urlInput = $('settingAccountURL');
        var resp = await api('/api/settings/account-url', { method: 'POST', body: { url: urlInput ? urlInput.value.trim() : '' } });
        toast((resp && resp.message) || '账号服务地址已保存');
        await loadSettings();
        return;
      }
      case 'settings-clear-account-url': {
        if (!requireConfirm('确定清除自定义账号服务地址？将回退到环境变量或默认地址。')) return;
        var clearResp = await api('/api/settings/account-url', { method: 'POST', body: { url: '' } });
        toast((clearResp && clearResp.message) || '已清除自定义账号服务地址');
        await loadSettings();
        return;
      }
      case 'settings-remove-lighthouse':
        if (!requireConfirm('确定移除该灯塔配置（同时移除核心信任并断开连接）？')) return;
        await api('/api/settings/lighthouse/remove', { method: 'POST', body: { publicKey: target.dataset.key } });
        toast('已移除灯塔配置');
        await loadSettings();
        return;
      default:
        return;
    }
  }

  document.addEventListener('click', async function (event) {
    var target = event.target.closest('[data-action]');
    if (!target) return;
    var action = target.getAttribute('data-action');
    var isButton = target.tagName === 'BUTTON';
    if (isButton) {
      if (target.disabled) return;
      busyButton(target, true);
    }
    try {
      await handleAction(action, target);
    } catch (err) {
      if (!(err && err.handled)) {
        toast(err && err.message ? err.message : String(err), true);
      }
    } finally {
      if (isButton) busyButton(target, false);
    }
  });

  // ---------------- bootstrap ----------------

  document.querySelectorAll('.nav-btn').forEach(function (btn) {
    btn.addEventListener('click', function () {
      switchPage(btn.getAttribute('data-page'));
    });
  });

  var refreshBtn = $('refreshBtn');
  if (refreshBtn) refreshBtn.addEventListener('click', function () { loadPage(currentPage); });
  var logoutBtn = $('logoutBtn');
  if (logoutBtn) logoutBtn.addEventListener('click', function () { logout(); });

  var loginForm = $('loginForm');
  if (loginForm) {
    loginForm.addEventListener('submit', async function (event) {
      event.preventDefault();
      var input = $('loginPassword');
      var button = $('loginButton');
      var errorBox = $('loginError');
      var password = input ? input.value : '';
      if (errorBox) errorBox.textContent = '';
      if (button) button.disabled = true;
      if (input) input.value = '';
      try {
        await loginWithPassword(password);
      } catch (err) {
        if (errorBox) errorBox.textContent = err && err.message ? err.message : '登录失败';
      } finally {
        if (button && button.isConnected) button.disabled = false;
      }
    });
  }

  bootSession();
})();
