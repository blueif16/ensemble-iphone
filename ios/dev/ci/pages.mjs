// The pages that are photographed: every address of App/Way.swift, with what Core/Sample.swift has there. `main`: also with the largest text
const at = (...parts) => `#/${parts.map(encodeURIComponent).join("/")}`;
const its = (id) => `${"5a".repeat(16)}/${id}`; // on the sample's first computer

export const PAGES = [
  { name: "inbox", address: "#/", main: true },
  { name: "chats", address: at("chats"), main: true },
  { name: "projects", address: at("projects"), main: true },
  { name: "project", address: at("project", its("shop")) },
  { name: "project-files", address: at("project", its("shop"), "files", "src") },
  { name: "chat", address: at("chat", its("bee")), main: true },
  { name: "chat-question", address: at("chat", its("harbor-title")) },
  { name: "step-film", address: at("chat", its("bee"), "step", "film"), main: true },
  { name: "step-pictures", address: at("chat", its("bee-de"), "step", "storyboard") },
  { name: "step-text", address: at("chat", its("harbor"), "step", "script") },
  { name: "review", address: at("review", its("r1")) },
  { name: "workflows", address: at("workflows") },
  { name: "workflow", address: at("workflow", its("built-in:hyperframes")) },
  { name: "run", address: at("run", its("built-in:hyperframes")) },
  { name: "new", address: at("new"), main: true }, // it opens with the keyboard up
  { name: "computers", address: at("computer") },
  { name: "add-device", address: at("join") },
  { name: "account", address: at("account") },
];

// The image has these three already. One that it would have to make first takes minutes more to start.
export const DEVICES = [
  { folder: "large", name: "iPhone 17 Pro Max", width: 880 },
  { folder: "small", name: "iPhone 17e", width: 780 },
  { folder: "ipad", name: "iPad (A16)", width: 1230 },
];
export const LOOKS = ["light", "dark", "largest-text"];
