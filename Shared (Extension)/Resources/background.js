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
