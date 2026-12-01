// Config arrives in this worker's URL; see AppState._swPath.
// Registered before Firebase so this click handler runs first.
self.addEventListener('notificationclick', (event) => {
  const fcm = (event.notification.data && event.notification.data.FCM_MSG) || {};
  const data = fcm.data || event.notification.data || {};
  event.notification.close();
  event.stopImmediatePropagation();
  const base = new URL('./', self.location.href);
  const target = new URL(data.type === 'approval' ? '#/owner' : '#/', base).href;
  event.waitUntil((async () => {
    const open = await clients.matchAll({ type: 'window', includeUncontrolled: true });
    const tab = open.find((c) => c.url.startsWith(base.href));
    if (!tab) return clients.openWindow(target);
    await tab.focus();
    // A tab this worker does not control cannot be navigated, only focused.
    if (data.type === 'approval') await tab.navigate(target).catch(() => clients.openWindow(target));
  })());
});

const config = Object.fromEntries(new URL(self.location.href).searchParams);
if (config.apiKey && config.projectId) {
  // Keep in step with supportedFirebaseJsSdkVersion in firebase_core_web.
  importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-app-compat.js');
  importScripts('https://www.gstatic.com/firebasejs/13.3.0/firebase-messaging-compat.js');
  firebase.initializeApp(config);
  // Messages with a notification block are shown by the SDK.
  firebase.messaging();
}
