#!/usr/bin/env python3
# Writes Docs/MCP-PARITY.md from AssistantParity.swift and the tool catalog.
# Run from anywhere: python3 Scripts/mcp-parity-doc.py
import os
import re,glob,sys
root=sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src=open(root+'/Custodian/Core/Services/Assistants/AssistantParity.swift').read()
body=src[src.index('static let entries'):src.index('static let workflowSteps') if 'static let workflowSteps' in src else len(src)]
entries=[]
for m in re.finditer(r'\.init\((".*?)\)\s*,\s*\n', body, re.S):
    t=m.group(1)
    strs=re.findall(r'"((?:[^"\\]|\\.)*)"', t.split('labels:')[0].split('tools:')[0].split('userOnly:')[0])
    place,action=strs[0],strs[1]
    tools=re.findall(r'"([a-z_]+)"', re.search(r'tools:\s*\[(.*?)\]',t,re.S).group(1)) if 'tools:' in t else []
    uo=re.search(r'userOnly:\s*((?:"(?:[^"\\]|\\.)*"\s*\+?\s*)+)',t,re.S)
    reason=''.join(re.findall(r'"((?:[^"\\]|\\.)*)"',uo.group(1))) if uo else ''
    entries.append((place,action,tools,reason))
tools=[]
for f in sorted(glob.glob(root+'/Custodian/Features/Assistants/*.swift')):
    s=open(f).read()
    for chunk in s.split('AssistantTool(')[1:]:
        m=re.match(r'\s*name:\s*"([a-z_]+)",\s*title:\s*"((?:[^"\\]|\\.)*)"', chunk)
        if not m: continue
        k=re.search(r'kind:\s*\.(\w+)',chunk)
        tools.append((m.group(1),m.group(2),k.group(1) if k else '?'))
out=["# Assistant parity","",
"Custodian promises that anything you can do in the app, an assistant connected through MCP can do too, except for a few things that are deliberately yours alone. This page is that promise written out. It is generated from `AssistantParity.swift` by `Scripts/mcp-parity-doc.py`, and a test (`AssistantParityTests`) fails the build when a new button, menu item, toggle or workflow step appears in the app without a matching tool or a reason here.","",
"## App actions and their tools","","| Where | What | Assistant tools |","|---|---|---|"]
for p,a,t,r in entries:
    cell=', '.join(f'`{x}`' for x in t) if t else f'Not offered. {r}'
    if t and r: cell+=f' ({r})'
    out.append(f'| {p} | {a} | {cell} |')
out+=["","## Every tool","","Read tools work in any access mode. Write tools need write access, are logged in Assistant Activity and can be undone with `undo_change` (or Undo in the app) unless noted. Transfer tools move a large file in pieces for a later write; they need write access but change nothing by themselves.","","| Tool | Kind | What it does |","|---|---|---|"]
for n,ti,k in tools:
    out.append(f'| `{n}` | {k} | {ti} |')
out.append('| `undo_change` | write | Undo an earlier assistant change |')
open(root+'/Docs/MCP-PARITY.md','w').write('\n'.join(out)+'\n')
print(len(entries),'entries',len(tools),'tools')
