const topicInput = document.getElementById("topic");
const status = document.getElementById("status");
const saveButton = document.getElementById("save");
const testButton = document.getElementById("test");

function showStatus(message) {
  status.textContent = message;
}

saveButton.addEventListener("click", async () => {
  const topic = topicInput.value.trim();

  if (!/^[A-Za-z0-9_-]{8,200}$/.test(topic)) {
    showStatus("Проверьте тему: латинские буквы, цифры, _ и -");
    return;
  }

  saveButton.disabled = true;
  showStatus("Отправляю запрос…");

  try {
    const result = await browser.runtime.sendMessage({
      type: "SET_TOPIC",
      topic
    });

    if (result === undefined) {
      showStatus("Фоновый скрипт не вернул ответ");
    } else {
        if (result?.ok) {
          topicInput.value = "";
          showStatus("Тема сохранена в Связку ключей macOS");
        } else {
          showStatus(result?.error || "Не удалось сохранить тему");
        }
    }
  } catch (error) {
    showStatus(`Ошибка связи: ${String(error)}`);
  } finally {
    saveButton.disabled = false;
  }
});


testButton.addEventListener("click", async () => {
  testButton.disabled = true;
  showStatus("Отправляю…");

  try {
    const result = await browser.runtime.sendMessage({ type: "TEST_NOTIFY" });
    showStatus(result?.ok ? "Тестовое уведомление отправлено" : result?.error ?? "Ошибка отправки");
  } catch {
    showStatus("Не удалось связаться с компонентом macOS");
  } finally {
    testButton.disabled = false;
  }
});
