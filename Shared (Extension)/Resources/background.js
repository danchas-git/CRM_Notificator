function sendToNative(message) {
  return new Promise((resolve) => {
    browser.runtime.sendNativeMessage(
      "com.example.crmnotificator",
      message,
      (response) => {
        resolve(
          response ?? {
            ok: false,
            error: "Нет ответа от компонента macOS"
          }
        );
      }
    );
  });
}

const crmAddressPattern = "https://school.easy-mo.ru/customers-messages*";
const nativePort = browser.runtime.connectNative("com.example.crmnotificator");

nativePort.onMessage.addListener((message) => {
  if (message?.name !== "crmNotificator.openExistingCRMTab") return;

  browser.tabs.query({ url: crmAddressPattern }, (tabs) => {
    const crmTab = tabs?.find((tab) => Number.isInteger(tab.id));
    if (!crmTab) {
      console.warn("CRM Notificator: открытая вкладка Easy-MO не найдена");
      return;
    }

    const activateTab = () => {
      browser.tabs.update(crmTab.id, { active: true }, () => {
        if (browser.runtime.lastError) {
          console.warn("CRM Notificator: не удалось активировать вкладку Easy-MO", browser.runtime.lastError.message);
          return;
        }

        browser.tabs.sendMessage(crmTab.id, { type: "OPEN_UNANSWERED_DIALOGS" }, () => {
          if (browser.runtime.lastError) {
            console.warn("CRM Notificator: вкладка открыта, но не удалось выбрать «Без ответа»", browser.runtime.lastError.message);
          }
        });
      });
    };

    if (Number.isInteger(crmTab.windowId) && browser.windows?.update) {
      browser.windows.update(crmTab.windowId, { focused: true }, activateTab);
    } else {
      activateTab();
    }
  });
});

nativePort.onDisconnect.addListener(() => {
  if (browser.runtime.lastError) {
    console.warn("CRM Notificator: потеряно соединение с приложением", browser.runtime.lastError.message);
  }
});

browser.runtime.onMessage.addListener((message, sender, sendResponse) => {
  let nativeMessage;

  switch (message?.type) {
    case "SET_TOPIC":
      if (
        typeof message.topic !== "string" ||
        !/^[A-Za-z0-9_-]{8,200}$/.test(message.topic)
      ) {
        sendResponse({ ok: false, error: "Проверьте тему ntfy" });
        return;
      }

      nativeMessage = {
        action: "setTopic",
        topic: message.topic
      };
      break;

    case "TEST_NOTIFY":
      nativeMessage = { action: "test" };
      break;

    case "CRM_NEW_MESSAGE":
      nativeMessage = {
        action: "notify",
        sender: typeof message.sender === "string" ? message.sender : "",
        text: typeof message.text === "string" ? message.text : ""
      };
      break;

    default:
      return;
  }

  sendToNative(nativeMessage)
    .then(sendResponse)
    .catch((error) => {
      sendResponse({
        ok: false,
        error: String(error)
      });
    });

  return true;
});
