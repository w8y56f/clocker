# Clocker

[简体中文](README.md) · English

Clocker is a world clock for the macOS menu bar. Save the places you check most often to see their local times, dates, and time differences at a glance. Use the time scroller to see what a proposed meeting time means for everyone.

## Features

- **World clocks:** Search by city, country, or time zone. Give locations custom names and notes. Common time zones are searchable offline.
- **Menu bar and floating window:** Open the location cards from the menu bar, pin the panel, or switch to a floating window.
- **Time conversion:** Use the time scroller to preview another time, with optional UTC offsets and time differences relative to your Mac.
- **Desktop widgets:** See your saved locations without opening the panel. Digital clocks follow the panel order. Small shows the first location, medium shows up to three, and large shows up to six.
- **Calendar and reminders:** With permission, Clocker can show upcoming calendar events and let you set reminders for saved locations.

## About this fork

This project is a fork of [Clocker](https://github.com/n0shake/Clocker), created by Abhishek Banthia. Thanks to the original author and upstream contributors.

This fork builds on the original world clock with Simplified Chinese localization, localized dates, and refinements to card layouts, long labels, drag-and-drop ordering, and floating window behavior. You can preview a new order in Preferences and click **Apply Order** when ready. Copying all times follows the order of the cards on screen.

## Download and development

- Check this fork’s [GitHub Releases](https://github.com/w8y56f/clocker/releases) for available builds.
- To develop from source, open `Clocker/Clocker.xcodeproj` in Xcode and select the `Clocker` scheme. To run the widget, configure the app and widget with the same development team and shared App Group. Open the app and add locations before selecting Clocker Time Zones in the macOS widget gallery.
- See the [release guide](docs/updates.md) for packaging and Sparkle updates.

## License

MIT. Copyright © 2015–2026 Adrak Studio LLC.
