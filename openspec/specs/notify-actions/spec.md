# notify-actions Specification

## Purpose
Action buttons on the pushes sent from opsx windows: answer buttons that let the user pick an offered option from the phone, delivered back into the asking pane through the user's own ntfy, and link buttons that open the PR, preview or page the push is about.

## Requirements

### Requirement: Answer buttons for a single Claude question
A Claude Code `AskUserQuestion` push SHALL offer the options of the question when the tool input has exactly one question, it is not multi-select, and it has 1 to 3 options. Any other `AskUserQuestion` SHALL be relayed as a question without options and with no recorded nonce, so nothing can be typed from the phone. When `menu-keys` knows no reliable key sequence for the question menu, the same no-nonce rule SHALL apply.

#### Scenario: Two options become two buttons
- **WHEN** the `PreToolUse` hook fires in an opsx pane for one single-select question with options `rebase` and `merge`
- **THEN** the relay message lists `rebase | merge` and a nonce is recorded for the pane

#### Scenario: Multi-select gets no answer buttons
- **WHEN** the hook fires for one question with `multiSelect: true` and 2 options
- **THEN** a relay message is sent and no nonce is recorded for the pane

#### Scenario: Four options get no answer buttons
- **WHEN** the hook fires for one single-select question with 4 options
- **THEN** a relay message is sent and no nonce is recorded for the pane

### Requirement: Answer buttons for a PR question
`pr.sh note <pr> "<question>" --option <label>` SHALL accept the option 1 to 3 times, and its relay message SHALL offer those options. More than 3 options SHALL fail the command before anything is recorded or sent. A note without options SHALL still record a nonce, so a free-text answer can be typed.

#### Scenario: Note with options
- **WHEN** `pr.sh note 42 "rebase onto main or develop?" --option main --option develop` runs with notifications configured
- **THEN** the relay message lists `main | develop`, and the state file has the `ask=` line

#### Scenario: Too many options
- **WHEN** `pr.sh note 42 "pick" --option a --option b --option c --option d` runs
- **THEN** it exits non-zero, no `ask=` line is added and no message is sent

### Requirement: Live nonce
Each answer push SHALL record its nonce, kind, time and offered options on the asking window. A nonce SHALL be live only while it is recorded, at most 1 hour old, and the window still shows that question: for a Claude question the pane's visible screen still shows the question text, for a PR question the PR state still has that `ask=` line. A newer answer push for the same window SHALL replace the older nonce.

#### Scenario: Newer question replaces the nonce
- **WHEN** two answer pushes are sent for the same window
- **THEN** a reply with the first push's nonce does not act

#### Scenario: Expired nonce
- **WHEN** a reply arrives for a nonce recorded more than 1 hour ago
- **THEN** nothing is typed into the pane

### Requirement: A later prompt ends a Claude nonce
Any later AskUserQuestion from the asking pane, with or without answer buttons, and any permission prompt from it SHALL forget that pane's Claude nonce, so a late tap never reaches a menu the push did not show.

#### Scenario: A later question without buttons ends the nonce
- **WHEN** a Claude question with 2 options got answer buttons, then the same pane asks a question with 4 options or shows a permission prompt, then a reply with the first nonce arrives
- **THEN** nothing is typed into the pane and one push saying it was already answered is sent

### Requirement: Listener delivers a valid reply once
For a well-formed answer with a live nonce, the listener SHALL deliver it into the asking pane and then forget the nonce, so a second answer with the same nonce does nothing. An answer that matches option n, ignoring case, SHALL be delivered as today:
- a PR answer types the option's label as one line through `opsx-window.sh type`;
- a Claude answer sends the key sequence printed by `opsx-notify.sh menu-keys <n>`.

#### Scenario: PR answer typed once
- **WHEN** an answer `ANSWER <nonce>: develop` arrives twice for a live PR nonce whose options are `main` and `develop`, and whose pane runs the agent CLI
- **THEN** the pane receives `develop` followed by Enter exactly once

#### Scenario: Claude answer sends the menu keys
- **WHEN** an answer `ANSWER <nonce>: Rebase` arrives for a live Claude nonce whose options are `rebase` and `merge`, and the pane runs `claude` and shows the question text
- **THEN** the pane receives exactly the key sequence of `opsx-notify.sh menu-keys 1`

### Requirement: Stale tap reports already answered
A well-formed answer whose nonce is not live (used, replaced, expired, or the window no longer shows the question) SHALL type nothing. It SHALL send one push saying the question was already answered or has expired, unless the answer is `(answered elsewhere)`. Such pushes SHALL be sent at most once per nonce and at most 10 per hour in total. A delivered answer SHALL send no confirmation push.

#### Scenario: Answered at the terminal first
- **WHEN** a PR question's `ask=` line was cleared and then its delivery completes with a user answer
- **THEN** nothing is typed and exactly one push saying it was already answered is sent

### Requirement: Listener survives the server
The listener SHALL keep running when the local API cannot be reached, retrying after a wait that grows after each failure up to 60 seconds. On each attempt it SHALL read the automation `url` and `headers` again, because OpenBot uses a new port and token at each start. Deliveries that were open before a restart SHALL be polled again. Delivery ids that OpenBot no longer knows (`404`) SHALL be dropped without typing anything.

#### Scenario: OpenBot restarted
- **WHEN** the fake API moves to a new port and token while a delivery is open, and the delivery then completes with a valid answer
- **THEN** the listener reads the new files and types the answer once

#### Scenario: Old replies are not replayed
- **WHEN** a delivery with a valid `ANSWER` line completed before the listener started and is not in its open-delivery list
- **THEN** the listener types nothing for it

### Requirement: Link buttons
Decision and finished pushes SHALL include, in the event text, the links that exist: the PR URL for a `pr-<n>` window with `@opsx_pr_repo` (`https://github.com/<repo>/pull/<n>`), the preview URL that `opsx-preview.sh url <change>` prints, and a `/fork` page pane's recorded page URL. A link that does not exist SHALL be left out.

#### Scenario: PR link
- **WHEN** `mark pr-42 done` sends its push for a window tagged `@opsx_pr_repo` `acme/api`
- **THEN** the message text contains `https://github.com/acme/api/pull/42`

#### Scenario: No preview running
- **WHEN** `mark fix-x done` sends its push and no preview runs for `fix-x`
- **THEN** the message text has no preview URL

### Requirement: PR buttons for a change window maintaining a PR
A change window tagged `@opsx_pr=<n>` and `@opsx_pr_repo=<repo>` SHALL get the same PR link as a `pr-<n>` window. An answer to its `pr.sh note` question SHALL be typed into that change window.

#### Scenario: Open PR link from a change window
- **WHEN** `opsx-window.sh mark add-thing done` runs for a window with `@opsx_pr=42` and `@opsx_pr_repo=acme/api`
- **THEN** the message text contains `https://github.com/acme/api/pull/42`

#### Scenario: Answer typed into the change window
- **WHEN** `pr.sh note 42 "q" --option main --option develop` ran for PR 42 maintained in window `add-thing`, whose pane runs the agent CLI, and its delivery completes with `ANSWER <nonce>: develop`
- **THEN** `develop` and Enter are typed into window `add-thing` exactly once

### Requirement: Decision pushes ask a relay question
A decision push SHALL tell the relay agent to ask the user the question with its question tool, offering the recorded options and allowing a typed answer. It SHALL also tell the agent to end its turn with exactly `ANSWER <nonce>: <answer>`. The nonce SHALL be 32 random hex characters, minted per push and recorded with the kind, time and options on the asking window.

#### Scenario: Options in the message
- **WHEN** `pr.sh note 42 "rebase onto main or develop?" --option main --option develop` runs against a fake OpenBot API
- **THEN** the message text contains the question, `main | develop`, and `ANSWER ` followed by the 32-hex nonce recorded for the window

### Requirement: Answer read from the delivery
The listener SHALL poll the delivery of each open decision push. When the delivery completes, it SHALL act only on the last line of the answer that matches `^ANSWER ([0-9a-f]{32}): (.+)$` whose nonce equals the push's nonce. A completed delivery without such a line SHALL type nothing and send one finished push saying the answer could not be read.

#### Scenario: Malformed answer
- **WHEN** the fake delivery completes with answer `Sure, I picked main for you`
- **THEN** nothing is typed into the pane and one push saying the answer could not be read is sent

#### Scenario: Wrong nonce
- **WHEN** the fake delivery completes with an `ANSWER` line whose nonce is not the push's nonce
- **THEN** nothing is typed into the pane

### Requirement: Free-text answers are sanitized
An answer that matches no recorded option label, ignoring case, SHALL be typed as free text. Before typing, it SHALL be cut to its first line, stripped of control characters and capped at 500 characters. It SHALL be typed only through `opsx-window.sh type`. For a PR question, leading blanks and punctuation SHALL be removed first (no `!` shell or `/` slash command); if nothing is left, nothing SHALL be typed.

#### Scenario: Free text to a PR question
- **WHEN** a live PR nonce, whose relay question was seen open and whose pane runs the agent CLI, gets the answer `use develop but squash first`
- **THEN** the pane receives `use develop but squash first` followed by Enter exactly once

#### Scenario: Control characters removed
- **WHEN** a live PR nonce, whose relay question was seen open and whose pane runs the agent CLI, gets an answer that contains an escape character
- **THEN** the typed text contains no character below 0x20 and no 0x7f

### Requirement: Free text to a Claude question
For a Claude question, a free-text answer SHALL send `menu-keys <options+1>` to reach the question's typed-answer entry, then type the text and press Enter. When `menu-keys` knows no reliable sequence for that entry, nothing SHALL be typed, and one push SHALL say the answer must be given in the terminal.

#### Scenario: Typed answer to a Claude question
- **WHEN** a live Claude nonce with 2 options, whose relay question was seen open and whose pane runs `claude` and shows the question, gets the answer `neither, stop here`
- **THEN** the pane receives the key sequence of `menu-keys 3`, then `neither, stop here` and Enter

### Requirement: Answers are typed only into the agent CLI
Before it types an answer (an option, its menu keys, or free text), the listener SHALL check that the asking pane's foreground process is the agent CLI, never a shell: `claude` for a Claude question; for a PR question a known agent CLI or the window's `@opsx_agent_cli`, directly or as a `node`, `bun` or `deno` script. Otherwise nothing SHALL be typed, the nonce SHALL be forgotten, and one push SHALL say to answer in the terminal.

#### Scenario: PR pane back at a shell
- **WHEN** a live PR nonce gets an answer while the asking pane runs `bash` (the agent CLI exited)
- **THEN** nothing is typed and one push says the window no longer runs its agent CLI

### Requirement: Free text needs an open relay question
Free text SHALL be typed only when the listener saw the relay agent's question for that delivery open in OpenBot (`GET /pending` while the delivery ran, recorded once as `asked=<requestId>`; `/pending` is not read again for that delivery after that). A free-text answer without it SHALL type nothing and send one push that says to answer in the terminal. Option answers do not need it.

#### Scenario: Free text the relay never asked for
- **WHEN** a decision delivery completes with `ANSWER <nonce>: <text>` that matches no option, and no open relay question was seen for it
- **THEN** nothing is typed and one push says to answer in the terminal

### Requirement: Stale questions are closed in OpenBot
When a nonce stops being live while its relay question is still pending, the listener SHALL answer that pending prompt through `POST /prompts/:requestId/answer` with `(answered elsewhere)`. It SHALL type nothing for the answer that follows.

#### Scenario: Cleared at the terminal while pending
- **WHEN** a PR question's `ask=` line is cleared with `pr.sh note 42 --clear` while its relay prompt is pending in the fake API
- **THEN** the fake API receives one prompt answer `(answered elsewhere)` for that request, and nothing is typed into the pane
