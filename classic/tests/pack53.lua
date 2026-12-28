-- Exercise the same path as 0.52, including optional real JSON and media I/O.
local dir=arg[0]:gsub('\\','/'):match('^(.*)/') or '.'
assert(loadfile(dir..'/pack52.lua'))('wide')
