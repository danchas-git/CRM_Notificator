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
    const time = [...detailsCell.querySelectorAll("sup")]
      .map((element) => element.textContent.trim())
      .find((value) => /^\d{2}:\d{2}:\d{2}$/.test(value)) ?? "";

    if (!sender || !text) return null;
    return { sender, text, time };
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
    const signature = [dialog.sender, dialog.time, dialog.text]
      .map((part) => part.replace(/\s+/g, " ").trim())
      .join("\u001f");
    const now = Date.now();

    // The CRM can emit several DOM mutations for one message while updating
    // its counters and replacing the list. Ignore an identical event briefly.
    for (const [key, sentAt] of recentNotifications) {
      if (now - sentAt > 5_000) recentNotifications.delete(key);
    }
    if (recentNotifications.has(signature)) return;
    recentNotifications.set(signature, now);

    browser.runtime.sendMessage({
      type: "CRM_NEW_MESSAGE",
      sender: dialog.sender,
      text: dialog.text,
      time: dialog.time
    }).then((response) => {
      if (!response?.ok) {
        console.warn("CRM Notificator: уведомление не отправлено", response?.error ?? "нет ответа");
      }
    }).catch((error) => {
      console.warn("CRM Notificator: ошибка связи с расширением", error);
    });
  }

  const recentNotifications = new Map();

  function selectUnansweredDialogs(attempt = 0) {
    const link = [...document.querySelectorAll(".nav-dialogs > li > a")]
      .find((item) => item.textContent.replace(/\s+/g, " ").trim().includes("Без ответа"));

    if (link) {
      const tab = link.closest("li");
      if (!tab?.classList.contains("active")) link.click();
      return;
    }

    if (attempt < 20) {
      setTimeout(() => selectUnansweredDialogs(attempt + 1), 250);
    }
  }

  browser.runtime.onMessage.addListener((message) => {
    if (message?.type !== "OPEN_UNANSWERED_DIALOGS") return;
    selectUnansweredDialogs();
  });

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
  let notificationTimer = null;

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
      // Collapse bursts of count changes into one read after the CRM settles.
      if (notificationTimer) clearTimeout(notificationTimer);
      notificationTimer = setTimeout(() => {
        notificationTimer = null;
        sendLatestDialog();
      }, 500);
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
