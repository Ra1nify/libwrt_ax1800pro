#!/bin/sh
# Drop unpublished feed lines from distfeeds.list so `apk update` exits
# cleanly. The bandix feeds are not published to any mirror (all return 404
# upstream), so they can never update on an installed system. This must run
# after 99-default-settings-chinese rewrites the mirror host, hence the zz name.
sed -i '/bandix/d' /etc/apk/repositories.d/distfeeds.list
exit 0
