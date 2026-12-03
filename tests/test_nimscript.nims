## Import the package under NimScript and exercise the lookup path.
## `equalMem` is not available there, so this catches C-only symbols leaking
## into the VM fallback.

import ../src/htmlparser

doAssert entityToRune("amp").ord == 38
doAssert entityToUtf8("amp") == "&"
echo "ok"
