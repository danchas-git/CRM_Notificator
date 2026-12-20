 (() => {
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
       browser.runtime.sendMessage({
         type: "CRM_NEW_MESSAGE",
         sender: dialog.sender,
         text: dialog.text
       }).catch(() => {});
       return;
     }

       if (attempt < 8) {
         setTimeout(() => sendLatestDialog(attempt + 1), 250);
         return;
       }
       
     // Если CRM так и не показала строку, оставляем запасное общее уведомление.
     browser.runtime.sendMessage({
       type: "CRM_NEW_MESSAGE",
       sender: "",
       text: ""
     }).catch(() => {});
   }

   function watchDialogsTab(tabList) {
     function readCount() {
       const link = [...tabList.querySelectorAll("a")]
         .find((item) => item.textContent.includes("Без ответа"));

       const badge = link?.querySelector(".badge");
       if (!badge) return null;

       const digits = badge.textContent.replace(/[^\d]/g, "");
       if (!digits) return null;

       return Number.parseInt(digits, 10);
     }

     let previousCount = readCount() ?? 0;
     let missingTimer;

     const observer = new MutationObserver(() => {
       const currentCount = readCount();

       if (currentCount === null) {
         if (!missingTimer) {
           missingTimer = setTimeout(() => {
             previousCount = 0;
             missingTimer = null;
           }, 1500);
         }
         return;
       }

       clearTimeout(missingTimer);
       missingTimer = null;

       if (currentCount > previousCount) {
         setTimeout(() => sendLatestDialog(), 300);
       }

       previousCount = currentCount;
     });

     observer.observe(tabList, {
       subtree: true,
       childList: true,
       characterData: true
     });
   }

   const existingTabList = document.querySelector(".nav-dialogs");

   if (existingTabList) {
     watchDialogsTab(existingTabList);
     return;
   }

   const pageObserver = new MutationObserver(() => {
     const tabList = document.querySelector(".nav-dialogs");

     if (tabList) {
       pageObserver.disconnect();
       watchDialogsTab(tabList);
     }
   });

   pageObserver.observe(document.documentElement, {
     subtree: true,
     childList: true
   });
 })();
