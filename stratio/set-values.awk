# Sets keys of a YAML file made of block mappings (such as a chart's values.yaml) without reformatting the rest,
# because hose runs doHelmChart in its cicdtools container, which has no yq.
# Usage: awk -v set='a.b.c=value;a.d=other' -f stratio/set-values.awk values.yaml > new-values.yaml
# The values are written double-quoted. It fails unless every key is found exactly once.
BEGIN {
  n = split(set, pairs, ";")
  for (i = 1; i <= n; i++) {
    eq = index(pairs[i], "=")
    want[substr(pairs[i], 1, eq - 1)] = substr(pairs[i], eq + 1)
  }
}

# A mapping key: not a comment nor a list item, followed by ": " or the end of the line.
/^ *[^ #-][^:]*:( |$)/ {
  match($0, /^ */)
  indent = RLENGTH
  rest = substr($0, indent + 1)
  key = substr(rest, 1, index(rest, ":") - 1)
  while (depth > 0 && indents[depth] >= indent) depth--
  path = depth ? paths[depth] "." key : key
  depth++
  indents[depth] = indent
  paths[depth] = path
  if (path in want) {
    found[path]++
    print substr($0, 1, indent) key ": \"" want[path] "\""
    next
  }
}

{ print }

END {
  for (path in want) {
    if (found[path] != 1) {
      printf "set-values.awk: %s found %d times, expected once\n", path, found[path] > "/dev/stderr"
      failed = 1
    }
  }
  exit failed
}
