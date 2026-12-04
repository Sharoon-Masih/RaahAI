import re
import zlib

with open('docs/RaahAI_Frontend_v2_Build_Plan.pdf', 'rb') as f:
    data = f.read()

objects = data.split(b'endobj')
text_chunks = []
for obj in objects:
    if b'stream' in obj:
        s_idx = obj.find(b'stream')
        content_start = s_idx + 6
        if obj[content_start:content_start+1] == b'\r':
            content_start += 1
        if obj[content_start:content_start+1] == b'\n':
            content_start += 1
        e_idx = obj.rfind(b'endstream')
        raw_stream = obj[content_start:e_idx]
        try:
            decomp = zlib.decompress(raw_stream)
            text_chunks.append(decomp)
        except Exception:
            pass

for i, chunk in enumerate(text_chunks):
    # find all strings in parentheses (xxx)
    strings = re.findall(rb'\((.*?)\)', chunk)
    decoded = [s.decode('latin1', errors='ignore') for s in strings if len(s) > 2]
    joined = ' '.join(decoded)
    if 'T5' in joined or 'Phase 5' in joined or 'Volunteer' in joined or 'T6' in joined:
        print(f"--- Stream {i} ---")
        print(joined[:300])
