#!/bin/bash
# Run once a week, with the iPhone connected and unlocked.
exec /bin/bash "$(dirname "$0")/2-Install-App.command" --refresh
