'use strict';
'require view';
'require form';
'require uci';
'require fs';
'require ui';
'require poll';

return view.extend({
	load: function() {
		return uci.load('gullix');
	},

	render: function() {
		var map = new form.Map('gullix', _('Gullix Gateway'),
			_('Configure the Gullix gateway core, shared LAN CIDRs, firewall forwarding and service settings. Click "Save & Apply" to save UCI, then click "Apply gateway rules" to synchronize nftables/UCI and restart the core if running.'));

		var gateway = map.section(form.NamedSection, 'gateway', 'gateway', _('Gateway'));
		gateway.addremove = false;

		var o = gateway.option(form.Flag, 'enabled', _('Enable gateway forwarding'),
			_('Allow Gullix TUN peers to reach the configured LAN CIDRs only. WAN forwarding and default routes are never enabled.'));
		o.default = '0';

		o = gateway.option(form.Value, 'lan_if', _('LAN interface'), _('LAN bridge/interface such as br-lan.'));
		o.default = 'br-lan';
		o.datatype = 'string';
		o.rmempty = false;

		o = gateway.option(form.DynamicList, 'shared_lan', _('Shared LAN CIDRs'),
			_('IPv4 LAN subnets shared with authorized TUN peers (up to 8, no overlaps, no 0.0.0.0/0, no 10.240.0.0/16). Must match nft rules for access to work.'));
		o.datatype = 'cidr4';
		o.placeholder = '192.168.2.0/24';
		o.rmempty = true;

		o = gateway.option(form.Flag, 'masquerade', _('Source NAT (optional)'),
			_('Only enable when this gateway is not the LAN default gateway. Hides the remote TUN source IP from LAN hosts; see README.'));
		o.default = '0';

		o = gateway.option(form.Flag, 'auto_route', _('Automatically install peer LAN routes'),
			_('When enabled (default), this node automatically installs and removes routes for LAN CIDRs advertised by authorized gateway peers.'));
		o.default = '1';

		o = gateway.option(form.Button, '_apply', _('Apply gateway rules'),
			_('Synchronize UCI to the core gateway settings/nftables and reload firewall4. Does not stop a disabled core.'));
		o.inputstyle = 'apply';
		o.onclick = function() {
			return fs.exec('/usr/sbin/gullix-gateway-sync', [ 'apply' ]).then(function(res) {
				if (res.code === 0) {
					ui.addNotification(null, E('p', _('Gateway rules applied. The core was restarted if running.')), 'info');
				} else {
					ui.addNotification(null, E('p', _('Failed to apply gateway rules (click Save & Apply first): ') + (res.stderr || '')), 'error');
				}
			}).catch(function(err) {
				ui.addNotification(null, E('p', _('Failed to apply gateway rules: ') + err), 'error');
			});
		};

		var service = map.section(form.NamedSection, 'service', 'service', _('Service'));
		service.addremove = false;
		o = service.option(form.Value, 'prefix', _('Binary directory'));
		o.datatype = 'string';
		o.default = '/opt/gullix';
		o = service.option(form.Value, 'data_dir', _('Data directory'));
		o.datatype = 'string';
		o.default = '/etc/gullix/data';
		o = service.option(form.Flag, 'web_enabled', _('Enable loopback Web console'));
		o.default = '0';
		o = service.option(form.Value, 'web_listen', _('Web listen address'));
		o.datatype = 'string';
		o.default = '127.0.0.1:8787';

		return map.render();
	}
});
