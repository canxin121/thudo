#!/usr/bin/env python3
"""Read Shuimuli's sanitized JSONL only. Never inspect credentials or HTTP dumps."""
import argparse
import json
from pathlib import Path

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--module', choices=['api','auth','http','session','security','storage','validation'])
    parser.add_argument('--level', choices=['ERROR','WARN','INFO','DEBUG','TRACE'])
    parser.add_argument('--service', choices=['identity','webvpn','learn','registrar','info','library','classroom','electricity','campus_card','tunet','usereg','overview','service'])
    parser.add_argument('--operation-id', type=int)
    parser.add_argument('--tail', type=int, default=100)
    args = parser.parse_args()
    if not 1 <= args.tail <= 10000: parser.error('--tail must be between 1 and 10000')
    from collections import deque
    output = deque(maxlen=args.tail)
    for path in sorted(args.directory.glob('events.*.jsonl')):
        if path.is_symlink(): continue
        with path.open() as stream:
            for line in stream:
                try: record = json.loads(line)
                except ValueError: continue
                if record.get('schema') != 1: continue
                if args.module and record.get('module') != args.module: continue
                if args.level and record.get('level') != args.level: continue
                fields = record.get('fields', {})
                if args.service and fields.get('service') != args.service and not any(s.get('service') == args.service for s in record.get('spans', [])): continue
                if args.operation_id is not None and fields.get('operation_id') != args.operation_id and not any(s.get('operation_id') == args.operation_id for s in record.get('spans', [])): continue
                output.append(json.dumps(record, ensure_ascii=False))
    print('\n'.join(output))
if __name__ == '__main__': main()
