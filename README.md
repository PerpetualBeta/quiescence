# Quiescence

A menu bar app that hides or quits apps after you stop using them for a set time.

- Add apps from the running list or from /Applications.
- Each app has a Hide timer and a Quit timer. Turn on either or both, each from 1 to 1440 minutes of idle time.
- Hiding does not reset idle time. With Hide after 10 and Quit after 60, an idle app is hidden at 10 minutes and quit at 60.
- An app's idle time starts when it stops being the frontmost app.
- Quiescence never hides or quits the frontmost app, whatever its timeout.
- Quit asks the app to quit politely. If the app refuses (for example, it has an unsaved document), Quiescence waits one more full timeout before it asks again.

Requires macOS 14 or later. Universal binary (Apple silicon and Intel).

## Build

    ./build.sh

The script builds `build/Quiescence.app`, signs it, and installs it in /Applications.
