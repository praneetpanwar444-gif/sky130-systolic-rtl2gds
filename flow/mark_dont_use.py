"""Copy a Liberty file, marking probe and low-power-flow cells dont_use so synthesis skips them."""
import re, sys
out = []
for line in open(sys.argv[1]):
    out.append(line)
    m = re.match(r'\s*cell\s*\(\s*"?([\w]+)"?\s*\)\s*\{', line)
    if m and re.search(r'__(probe|lpflow)', m[1]): out.append('    dont_use : "true";\n')
open(sys.argv[2], 'w').writelines(out)
