// For HTML built as a string: everything that is not markup of ours goes
// through one of these.
export const escape = (text) =>
  String(text).replace(/[&<>"]/g, (char) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[char])

// For text from ALLRIS, which may carry entities or markup: only its text, so
// that "&amp;" does not show as such. A parsed document runs no scripts.
export const escapeText = (html) =>
  escape(new DOMParser().parseFromString(String(html ?? ""), "text/html").body.textContent)
