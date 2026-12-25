'use strict';
'require view';

return view.extend({
	render: function() {
		var host = window.location.hostname || '192.168.50.1';
		var items = [
			{ title: '🖥️ ArsinPXE & Repair Shop Station', desc: 'بوت شبکه PXE (BIOS + UEFI) برای نصب ویندوز/لینوکس از SSD + آرشیو نرم‌افزار و درایورهای مغازه', url: 'http://' + host + ':8095/' },
			{ title: '⚡ ArsinHub Dashboard', desc: 'مرکز کنترل یکپارچه روتر با نمایش زنده CPU/RAM/USB/Wi-Fi و وضعیت سرویس‌ها', url: 'http://' + host + ':8888/' },
			{ title: '📁 ArsinLocalShare (Cloud & Media)', desc: 'اشتراک فایل پیشرفته، استریم ویدئو با زیرنویس فارسی، حالت مهمان و نسخه رترو', url: 'http://' + host + ':8080/' },
			{ title: '🎮 ArsinArcade (HTML5 & Retro Emulators)', desc: 'بازی‌های آفلاین HTML5 و شبیه‌ساز میکرو، سگا، SNES، GBA و PS1 در مرورگر', url: 'http://' + host + ':8090/' },
			{ title: '⬇️ AriaNg Download Manager', desc: 'مدیریت دانلود مستقیم و تورنت روی حافظه USB روتر', url: 'http://' + host + '/ariang/' },
			{ title: '💻 Web SSH Terminal (ttyd)', desc: 'ترمینال خط فرمان روتر داخل مرورگر', url: 'http://' + host + ':7681/' }
		];

		return E('div', { 'class': 'cbi-map' }, [
			E('h2', {}, 'RT-AC68U CuRom — ArsinHub Quick Launch'),
			E('div', { 'class': 'cbi-map-descr' }, 'دسترسی سریع به تمام سرویس‌های اختصاصی نصب‌شده روی رام کاستوم ASUS RT-AC68U.'),
			E('div', { 'style': 'display:grid;grid-template-columns:repeat(auto-fill,minmax(280px,1fr));gap:14px;margin-top:16px;' },
				items.map(function(item) {
					return E('div', { 'class': 'cbi-section', 'style': 'padding:16px;border-radius:12px;margin:0;' }, [
						E('h3', { 'style': 'margin-top:0;' }, item.title),
						E('p', { 'style': 'opacity:0.85;min-height:42px;' }, item.desc),
						E('a', { 'class': 'btn cbi-button cbi-button-action', 'href': item.url, 'target': '_blank', 'rel': 'noopener' }, 'باز کردن (' + item.url + ')')
					]);
				})
			)
		]);
	},
	handleSaveApply: null,
	handleSave: null,
	handleReset: null
});
