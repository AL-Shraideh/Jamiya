// خدمة بسيطة لتفعيل التثبيت فقط؛ لا تخزّن شيئاً حتى تبقى البيانات والصفحة محدّثة دائماً.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', () => {});
