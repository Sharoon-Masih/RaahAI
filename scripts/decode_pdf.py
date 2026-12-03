import zlib, re

with open('docs/RaahAI_Frontend_v2_Build_Plan.pdf', 'rb') as f:
    data = f.read()

decompressed_streams = []
for m in re.finditer(rb'/Length\s+(\d+)\s*>>\s*stream[\r\n]+', data):
    length = int(m.group(1))
    start = m.end()
    stream_data = data[start:start+length]
    try:
        decomp = zlib.decompress(stream_data)
        decompressed_streams.append(decomp)
    except Exception:
        pass

cmap_dict = {}
for s in decompressed_streams:
    if b'beginbfrange' in s:
        for bs in re.findall(rb'beginbfrange(.*?)endbfrange', s, re.DOTALL):
            for l in bs.splitlines():
                parts = l.strip().split()
                if len(parts) >= 3:
                    try:
                        start = int(parts[0].strip(b'<>'), 16)
                        end = int(parts[1].strip(b'<>'), 16)
                        if not parts[2].startswith(b'['):
                            target_start = int(parts[2].strip(b'<>'), 16)
                            for c in range(start, end + 1):
                                cmap_dict[f'{c:04X}'] = chr(target_start + (c - start))
                    except Exception:
                        pass
    if b'beginbfchar' in s:
        for bs in re.findall(rb'beginbfchar(.*?)endbfchar', s, re.DOTALL):
            for l in bs.splitlines():
                parts = l.strip().split()
                if len(parts) >= 2:
                    try:
                        src = parts[0].strip(b'<>').decode('ascii').upper()
                        dst = int(parts[1].strip(b'<>'), 16)
                        cmap_dict[src] = chr(dst)
                    except Exception:
                        pass

print(f"Total mappings in CMap: {len(cmap_dict)}")

page_streams = [s for s in decompressed_streams if b'BT' in s]
print(f"Total pages: {len(page_streams)}")

for p_num, p_stream in enumerate(page_streams):
    text_pieces = []
    tokens = re.findall(rb'(<[0-9a-fA-F]+>|\[.*?\])\s*(Tj|TJ)', p_stream)
    for tok, op in tokens:
        if op == b'Tj':
            hex_str = tok.strip(b'<>').decode('ascii').upper()
            decoded = ''.join(cmap_dict.get(hex_str[i:i+4], '') for i in range(0, len(hex_str), 4))
            text_pieces.append(decoded)
        elif op == b'TJ':
            sub_hexes = re.findall(rb'<([0-9a-fA-F]+)>', tok)
            for sh in sub_hexes:
                hex_str = sh.decode('ascii').upper()
                decoded = ''.join(cmap_dict.get(hex_str[i:i+4], '') for i in range(0, len(hex_str), 4))
                text_pieces.append(decoded)
            text_pieces.append(' ')
    full_page = ''.join(text_pieces)
    if any(k in full_page for k in ['Phase 5', 'T5.', 'T6.', 'Phase 6']):
        print(f"=== PAGE {p_num + 1} ===")
        print(full_page)
        print("\n" + "="*50 + "\n")
