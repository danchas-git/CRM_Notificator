function show(platform, enabled, useSettingsInsteadOfPreferences) {
    document.body.classList.add(`platform-${platform}`);

    if (useSettingsInsteadOfPreferences) {
        document.querySelector('.state-on').textContent = 'Расширение включено. Управлять им можно в настройках расширений Safari.';
        document.querySelector('.state-off').textContent = 'Расширение выключено. Включите его в настройках расширений Safari.';
        document.querySelector('.state-unknown').textContent = 'Включите расширение в настройках расширений Safari.';
        document.querySelector('.open-preferences').textContent = 'Открыть настройки Safari…';
    }

    if (typeof enabled === 'boolean') {
        document.body.classList.toggle('state-on', enabled);
        document.body.classList.toggle('state-off', !enabled);
    } else {
        document.body.classList.remove('state-on', 'state-off');
    }
}

function sendToNative(action, value) {
    if (!window.webkit?.messageHandlers?.controller) return;
    const message = value === undefined ? action : { action, value };
    window.webkit.messageHandlers.controller.postMessage(message);
}

function setUpdaterState(state) {
    const version = document.getElementById('current-version');
    const status = document.getElementById('update-status');
    const checkButton = document.getElementById('check-updates');
    const autoUpdate = document.getElementById('auto-update');

    if (state.version) version.textContent = state.version;
    const configured = state.configured === true;
    checkButton.disabled = !configured;
    autoUpdate.disabled = !configured;
    autoUpdate.checked = state.automaticChecks === true;

    status.textContent = configured
        ? 'Автоматические проверки обновлений настроены.'
        : 'Канал обновлений пока не настроен.';
}

function setUpdateStatus(message) {
    document.getElementById('update-status').textContent = message;
}

document.querySelectorAll('.nav-button').forEach((button) => {
    button.addEventListener('click', () => {
        const pageName = button.dataset.page;
        document.querySelectorAll('.nav-button').forEach((item) => {
            item.classList.toggle('selected', item === button);
            if (item === button) {
                item.setAttribute('aria-current', 'page');
            } else {
                item.removeAttribute('aria-current');
            }
        });
        document.querySelectorAll('.page').forEach((page) => {
            page.hidden = page.id !== `page-${pageName}`;
        });
    });
});

document.querySelector('.open-preferences').addEventListener('click', () => {
    sendToNative('open-preferences');
});

document.getElementById('check-updates').addEventListener('click', () => {
    document.getElementById('update-status').textContent = 'Проверяю обновления…';
    sendToNative('check-updates');
});

document.getElementById('auto-update').addEventListener('change', (event) => {
    sendToNative('set-automatic-checks', event.target.checked);
});

document.querySelector('a[href^="mailto:"]').addEventListener('click', (event) => {
    event.preventDefault();
    sendToNative('feedback');
});

sendToNative('get-updater-state');
