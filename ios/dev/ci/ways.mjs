// The ways through the app that a program goes as a person would, and the states that it photographs on them. The ways are tests of ios/Walk/ by the same
// names (`in` is their class there), and a state is what `state:` says there. walk.mjs starts them, walked.mjs puts them on the page.
// `part`: which of the Macs that work at the same time goes it (parts.mjs). Those of the iPhone 17 Pro are in two parts that take about as long.
const way = (its, part) => (name, words) => ({ in: its, part, name, words });
const ways = way("Ways", "first"), states = way("States", "second"), small = way("Small", "small"), [outside, further] = ["first", "second"].map((part) => way("Outside", part));

export const WAYS = [
  ways("OtherDraftByLink", "A film's draft is open, and another draft is opened by its link"),
  ways("OtherDraftByNotice", "A film's draft is open, and another draft is opened by a notification"),
  ways("OtherDraftByPill", "A film's draft was open, and another draft is opened by the pill at the bottom"),
  ways("OtherChatByLink", "Words are typed in one chat, and another chat is opened by its link"),
  ways("OtherOverSheet", "A sheet or a film on the whole screen is open in Chats or Projects, and something else is opened by a notification or a link"),
  ways("Film", "Look at what waits, open a film, play it, write a note, send it, approve the next draft"),
  ways("Choice", "Answer a question with a choice"),
  ways("OwnWords", "Answer a question with own words"),
  ways("Permission", "Allow a command, and refuse one"),
  ways("NewChat", "Begin a new chat on a chosen computer, with a photo"),
  ways("Workflow", "Start a workflow"),
  ways("SearchAndStop", "Search a chat, and stop one that works"),
  ways("LookAround", "Look around without a computer"),
  ways("SignIn", "The sign-in page up to Apple's sheet, and the page for the number"),
  further("LockScreen", "Switch the lock screen on, and see an agent there and in the Dynamic Island"),
  ways("Account", "The account's page, as far as deleting asks once more"),
  further("Notices", "Switch notifications on, and open them with their buttons"),
  further("Share", "Share a photo from Photos"),
  outside("Widgets", "Put the widget on the home screen"),
  outside("Control", "Put the control into Control Center"),
  outside("Speaking", "Speak a note"),
  states("Begins", "Right after connecting"),
  states("Inbox", "The Inbox in its states"),
  states("Chats", "Lists: scrolling, swiping, holding, many of them"),
  states("Chat", "A chat in its states"),
  states("Step", "Drafts of each kind"),
  states("Person", "The person's page"),
  states("Computers", "One computer, a phone that may only look, a refused message, another version"),
  states("Order", "What is read out on the main pages, in its order"),
  states("Motion", "Reduce Motion"),
  small("Small", "The main pages on 375 x 667 points"),
  small("OtherInTray", "The page that runs a workflow is open, and New chat is opened by its address, twenty times"),
];

export const STATES = {
  "Outside the app": {
    "lock-works": "An agent on the lock screen", "lock-yours": "The person's turn on the lock screen", island: "The Dynamic Island", "island-open": "The Dynamic Island, opened",
    notice: "A notification", "notice-film": "A film's notification with its buttons", "notice-question": "A question's", "notice-permission": "A command's", "notice-lock": "A notification on the lock screen",
    "notice-service": "A notification as Apple brings it", share: "The share sheet", speaking: "Speaking", "widget-home": "The widget on the home screen", "widget-lock": "The widget on the lock screen",
    control: "Control Center",
  },
  "The start": { start: "The first page", apple: "Sign in with Apple", number: "The number", camera: "The camera", bell: "Whether this phone may ring" },
  Inbox: {
    "inbox-clear": "Nothing waits", "inbox-empty": "Nothing yet", "inbox-one": "One thing", "inbox-permission": "A command on the card", "card-picture": "A card with its picture", "inbox-long": "Many words",
    "inbox-asleep": "The computer is off, a heron asleep", "inbox-flying": "Herons in the air", "at-work": "Who is at work",
  },
  "Chats and projects": {
    "chats-empty": "None yet", "chats-many": "Many", "chats-scrolled": "The bar drawn back", "chats-right": "Pushed to the right", "chats-left": "Pushed to the left", "chats-hold": "Held", "projects-many": "Many projects",
    "project-chats": "A project with several chats",
  },
  "A chat": {
    "chat-works": "At work", "chat-keyboard": "With the keyboard", "chat-off": "Its computer is off", "chat-picked": "An answer picked", "chat-steps": "Its steps", "chat-stopped": "Stopped", "chat-secret": "A password",
    "chat-several": "Several answers", "chat-menu": "The “…” menu",
  },
  "A draft": {
    "step-pictures": "Six pictures", "step-choose": "One to choose", "step-text": "A text", "step-note": "Writing a note", "step-send": "Sending notes", "step-full": "The whole screen", "step-side": "The phone on its side",
  },
  "The person": {
    "device-number": "The number and the code for a device", keep: "How long things are kept", "computer-details": "A computer's details", account: "Signed in, with cloud and devices", "account-device": "One of the devices",
    "account-delete": "Deleting the account", "account-login": "Deleting asks for a login",
  },
  "Other states": {
    single: "One computer alone", logos: "The agents' logos", look: "A phone that may only look", refused: "A refused message", older: "An older computer", newer: "A newer computer", small: "375 x 667 points",
    motion: "The sky clears", "motion-reduced": "The same with Reduce Motion",
  },
};
