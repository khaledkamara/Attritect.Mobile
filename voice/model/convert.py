"""Tarteel's checkpoint as a file for whisper.cpp. Reads the numbers only: nothing stored in the checkpoint is run."""
import sys,json,struct,zipfile,pickle,numpy as np
d,out=sys.argv[1],sys.argv[2]
z=zipfile.ZipFile(d+'/pytorch_model.bin'); root=[n for n in z.namelist() if n.endswith('/data.pkl')][0][:-8]
class St: pass
def rebuild(s,off,size,stride,*a):
    n=int(np.prod(size)) if size else 1
    x=s[off:off+n].reshape(size); exp=[];p=1
    for k in reversed(size): exp.insert(0,p);p*=k
    assert list(stride)==exp or 1 in size,(size,stride); return x
class U(pickle.Unpickler):
    def find_class(self,m,n):
        if (m,n)==('collections','OrderedDict'): import collections;return collections.OrderedDict
        if (m,n)==('torch._utils','_rebuild_tensor_v2'): return rebuild
        if m=='torch' and n in('FloatStorage','HalfStorage'): return {'FloatStorage':np.float32,'HalfStorage':np.float16}[n]
        raise Exception('refused '+m+'.'+n)
    def persistent_load(self,p): return np.frombuffer(z.read(root+'data/'+p[2]),dtype=p[1])
sd=U(z.open(root+'data.pkl')).load()
m={'self_attn.k_proj':'attn.key','self_attn.q_proj':'attn.query','self_attn.v_proj':'attn.value','self_attn.out_proj':'attn.out','self_attn_layer_norm':'attn_ln','encoder_attn.q_proj':'cross_attn.query','encoder_attn.k_proj':'cross_attn.key','encoder_attn.v_proj':'cross_attn.value','encoder_attn.out_proj':'cross_attn.out','encoder_attn_layer_norm':'cross_attn_ln','fc1':'mlp.0','fc2':'mlp.2','final_layer_norm':'mlp_ln'}
top={'encoder.layer_norm':'encoder.ln_post','decoder.layer_norm':'decoder.ln'}
one={'encoder.embed_positions.weight':'encoder.positional_embedding','decoder.embed_positions.weight':'decoder.positional_embedding','decoder.embed_tokens.weight':'decoder.token_embedding.weight'}
h=json.load(open(d+'/config.json')); v=json.load(open(d+'/vocab.json')); f=np.array(json.load(open(d+'/preprocessor_config.json'))['mel_filters'],dtype=np.float32)
if f.shape[0]!=80: f=f.T
assert f.shape==(80,201)
o=open(out,'wb'); w=lambda *a:o.write(struct.pack('%di'%len(a),*a))
w(0x67676d6c,h['vocab_size'],1500,h['d_model'],h['encoder_attention_heads'],h['encoder_layers'],448,h['d_model'],h['decoder_attention_heads'],h['decoder_layers'],80,1,80,201); f.tofile(o)
bs=[*range(33,127),*range(161,173),*range(174,256)];cs=bs[:];n=0
for b in range(256):
    if b not in bs: bs.append(b);cs.append(256+n);n+=1
bd={chr(c):b for b,c in zip(bs,cs)}
t=sorted(v.items(),key=lambda x:x[1]); w(len(t))
for k,_ in t:
    b=bytes(bd[c] for c in k); w(len(b)); o.write(b)
for k,x in sd.items():
    if k=='proj_out.weight': continue
    p=k.split('.')[1:]
    if p[1]=='layers': name='.'.join([p[0],'blocks',p[2],m['.'.join(p[3:-1])],p[-1]])
    else:
        name='.'.join(p); name=one.get(name) or top.get('.'.join(p[:2]),'.'.join(p[:2]))+('.'+p[2] if len(p)>2 else '')
    if name in('encoder.conv1.bias','encoder.conv2.bias'): x=x.reshape(-1,1)
    f32=x.ndim<2 or name.endswith('positional_embedding') or name.startswith('encoder.conv') and name.endswith('bias')
    x=x.astype(np.float32 if f32 else np.float16); nm=name.encode(); w(x.ndim,len(nm),0 if f32 else 1,*x.shape[::-1]); o.write(nm); x.tofile(o)
o.close(); print(out,len(sd))
