const HOST = 'com.shelfsync.goodreads_cookie';

function notify(ok, message) {
  chrome.action.setBadgeBackgroundColor({ color: ok ? '#188038' : '#c5221f' });
  chrome.action.setBadgeText({ text: ok ? 'OK' : '!' });
  chrome.action.setTitle({ title: message });
  chrome.notifications.create({
    type: 'basic', iconUrl: 'icon.png',
    title: ok ? 'Kindle updated' : 'Kindle update failed', message,
  });
}

let running = false;
chrome.action.onClicked.addListener(async () => {
  if (running) return;
  running = true;
  chrome.action.setBadgeText({ text: '...' });
  try {
    const cookies = await chrome.cookies.getAll({ url: 'https://www.goodreads.com/' });
    const cookie = cookies.map((c) => `${c.name}=${c.value}`).join('; ');
    const reply = await chrome.runtime.sendNativeMessage(HOST, { cookie });
    notify(reply.ok, reply.message);
  } catch (e) {
    notify(false, e.message);
  } finally {
    running = false;
  }
});
