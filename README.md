# Zartock Chat Links

Makes web links in chat clickable, so one click brings up the link ready to
copy.

When someone pastes a link in chat, you normally have to type it out by hand.
With this addon the address turns into a link. Click it and a small box opens
with the address already selected, so Ctrl+C copies it.

## Features

- Picks up addresses starting with `http://`, `https://` or `www.`, plain ones
  like `wowhead.com/item=19019`, and IP addresses with a port (voice servers
  and the like).
- Click a link to get the copy box. It closes by itself after Ctrl+C.
- Shift-click a link to put the address into your chat input instead.
- Works in all the usual chat channels and in the guild message of the day.
- Leaves things like `v1.2`, `e.g.` and email addresses alone, as well as
  item, player and quest links.
- No setup needed. Settings are kept between sessions.

## Commands

| Command             | What it does                                              |
| ------------------- | --------------------------------------------------------- |
| `/zcl`              | Shows the help and your current settings.                 |
| `/zcl on` / `off`   | Turns link detection on or off.                           |
| `/zcl autoclose`    | Turns closing the copy box after Ctrl+C on or off.        |
| `/zcl color RRGGBB` | Changes the link colour, e.g. `/zcl color ff8800`.        |
| `/zcl copy <text>`  | Opens the copy box with whatever text you give it.        |
| `/zcl test`         | Prints a few sample links to try out.                     |

## Good to know

WoW does not let addons open a web browser or put text on the clipboard, so
the addon cannot open links for you. Selecting the address so that Ctrl+C
copies it is as close as an addon can get.

During some boss fights the game hides chat text from addons, so links sent
then are not made clickable. Links in the guild message of the day work in
the chat window only, not in the guild window.

## Feedback

Found a bug or have a suggestion? Please open an issue on the project's
GitHub page.
