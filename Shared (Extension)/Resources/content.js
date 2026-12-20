(() => {
  "use strict";

  function getLatestDialog() {
    const row = document.querySelector(
      ".table-dialogs tbody tr.dialog_school"
    );

    if (!row) return null;

    const detailsCell = [...row.children].find(
      (cell) =>
        cell.classList.contains("dialog-middle") &&
        cell.querySelector("a.cursor")
    );

    if (!detailsCell) return null;

    const sender = detailsCell
      .querySelector("a.cursor")
      ?.textContent.replace(/\s+/g, " ")
      .trim();

    const preview = [...detailsCell.children].find(
      (element) =>
        element.tagName === "DIV" &&
        !element.classList.contains("badge")
    );

    const text = preview?.textContent.replace(/\s+/g, " ").trim();

    if (!sender || !text) return null;
    return { sender, text };
  }

  function sendLatestDialog(attempt = 0) {
    const dialog = getLatestDialog();

    if (dialog) {
      sendCRMNotification(dialog);
      return;
    }

    if (attempt < 8) {
      setTimeout(() => sendLatestDialog(attempt + 1), 250);
      return;
    }

    sendCRMNotification({ sender: "", text: "" });
  }

  function sendCRMNotification(dialog) {
    browser.runtime.sendMessage({
      type: "CRM_NEW_MESSAGE",
      sender: dialog.sender,
      text: dialog.text
    }).then((response) => {
      if (!response?.ok) {
        console.warn("CRM Notificator: уведомление не отправлено", response?.error ?? "нет ответа");
      }
    }).catch((error) => {
      console.warn("CRM Notificator: ошибка связи с расширением", error);
    });
  }

  function readCount() {
    const tabList = document.querySelector(".nav-dialogs");
    if (!tabList) return null;

    const link = [...tabList.querySelectorAll("a")]
      .find((item) => item.textContent.includes("Без ответа"));

    if (!link) return null;

    const badge = link.querySelector(".badge");
    if (!badge) return 0;

    const digits = badge.textContent.replace(/[^\d]/g, "");
    if (!digits) return null;

    return Number.parseInt(digits, 10);
  }

  let previousCount = readCount();
  let missingTimer = null;
  let updateTimer = null;

  function handleUpdate() {
    const currentCount = readCount();

    if (currentCount === null) {
      if (!missingTimer) {
        missingTimer = setTimeout(() => {
          if (readCount() === null) previousCount = null;
          missingTimer = null;
        }, 1500);
      }
      return;
    }

    if (missingTimer) {
      clearTimeout(missingTimer);
      missingTimer = null;
    }

    // When the CRM first renders or replaces its tabs, take a fresh baseline.
    if (previousCount === null) {
      previousCount = currentCount;
      return;
    }

    if (currentCount > previousCount) {
      previousCount = currentCount;
      setTimeout(() => sendLatestDialog(), 300);
      return;
    }

    previousCount = currentCount;
  }

  function scheduleUpdate() {
    if (updateTimer) clearTimeout(updateTimer);
    updateTimer = setTimeout(() => {
      updateTimer = null;
      handleUpdate();
    }, 150);
  }

  // Observe the document, not one CRM node: the CRM replaces parts of its UI
  // during background refreshes, and a node-specific observer would go stale.
  const observer = new MutationObserver(scheduleUpdate);
  observer.observe(document, {
    subtree: true,
    childList: true,
    characterData: true
  });
})();
