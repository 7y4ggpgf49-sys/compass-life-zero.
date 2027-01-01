import test from 'node:test';
import assert from 'node:assert/strict';
import {EventEmitter} from 'node:events';
import {PassThrough} from 'node:stream';
import {localVoice} from './local-voice.mjs';

const request={text:'Local synthetic prompt',speed:1,voice:'bf_emma',confirm:'SYNTHESIZE ON PRIVATE SERVER'};
const env={ENABLE_KOKORO:'true',KOKORO_PYTHON:'/fixture/python',KOKORO_DIRECTORY:'/fixture/assets'};
function frame(count=4800,value=1) {
  const output=Buffer.alloc(count+4,value);
  output.writeUInt32LE(count,0);
  return output;
}
function fixture(timeout=1000) {
  const instances=[];
  const launch=(path,args,options)=>{
    assert.equal(path,env.KOKORO_PYTHON);
    assert.deepEqual(Object.keys(options.env).sort(),['LANG','OMP_NUM_THREADS','OPENBLAS_NUM_THREADS','PATH']);
    assert.ok(!args.join(' ').includes(request.text));
    const process=new EventEmitter();
    process.stdin=new PassThrough();
    process.stdout=new PassThrough();
    process.kill=()=>{process.stopped=true};
    instances.push(process);
    return process;
  };
  return {instances,voice:localVoice(env,launch,timeout)};
}
test('local speech is opt-in and validates commands before loading a model',()=>{
  for (const config of [{}, {...env,ENABLE_KOKORO:'false'}, {...env,KOKORO_DIRECTORY:'relative'}])
    assert.throws(()=>localVoice(config).render(request),{status:503});
  const {voice,instances}=fixture();
  for(const fields of [{confirm:''},{speed:NaN},{speed:1.3},{speed:'0.9'},{voice:'../unknown'},{text:' '},{text:'A'.repeat(211)}])
    assert.throws(()=>voice.render({...request,...fields}),{status:400});
  assert.equal(instances.length,0);
});
test('local speech reuses a single worker and validates split frames without sending credentials',async()=>{
  const {voice,instances}=fixture();
  for(let i=0;i<2;i++){
    const result=voice.render({...request,secret:'must never cross the pipe'});
    const child=instances[0];
    assert.deepEqual(JSON.parse(child.stdin.read().toString()),{text:request.text,speed:1,voice:'bf_emma'});
    assert.throws(()=>voice.render(request),{status:429});
    const pcm=frame();
    child.stdout.write(pcm.subarray(0,2));
    child.stdout.write(pcm.subarray(2,300));
    child.stdout.write(pcm.subarray(300));
    assert.deepEqual(await result,pcm.subarray(4));
  }
  assert.equal(instances.length,1);
  voice.close();
  assert.ok(instances[0].stopped);
});
test('local speech rejects invalid, silent and excessive output and resets a failed worker',async()=>{
  const {voice,instances}=fixture();
  for(const data of [frame(100),frame(4800,0),frame(4801),frame(960002),Buffer.concat([frame(),frame()])]){
    const result=voice.render(request);
    const child=instances.at(-1);
    child.stdout.write(data);
    await assert.rejects(result,{status:503});
    assert.ok(child.stopped);
  }
});
test('timeout, transport failure and abort cannot replay a previous utterance',async()=>{
  const {voice,instances}=fixture(20);
  const signal=new AbortController();
  const first=voice.render(request,signal.signal);
  signal.abort();
  await assert.rejects(first,{status:503});
  assert.throws(()=>voice.render(request,signal.signal),{status:503});
  const second=voice.render(request);
  instances[0].stdout.write(frame());
  await assert.rejects(second,{status:503});
  const third=voice.render(request);
  instances.at(-1).emit('error',Error('synthetic failure'));
  await assert.rejects(third,{status:503});
  assert.ok(instances.every(child=>child.stopped));
});
test('speech frames use exact allocations for every header split and maximum payload',async()=>{
  const {voice,instances}=fixture();
  for(let split=1;split<=4;split++){
    const pending=voice.render(request);
    const output=instances.at(-1).stdout;
    const packet=frame(split===4?960000:4800);
    output.write(packet.subarray(0,split));
    output.write(packet.subarray(split,4000));
    output.write(packet.subarray(4000));
    const pcm=await pending;
    assert.deepEqual(pcm,packet.subarray(4));
    assert.equal(pcm.buffer.byteLength,pcm.length);
  }
  voice.close();
});
test('partial speech and closed input fail immediately and permit a clean new request',async()=>{
  const {voice,instances}=fixture();
  const partial=voice.render(request);
  instances[0].stdout.end(frame().subarray(0,300));
  await assert.rejects(partial,{status:503});
  const current=voice.render(request);
  instances[1].stdin.emit('close');
  await assert.rejects(current,{status:503});
  const next=voice.render(request);
  instances[2].stdout.write(frame());
  await next;
  instances[2].stdin.write=()=>{throw Error('broken pipe')};
  await assert.rejects(voice.render(request),{status:503});
  assert.ok(instances.every(child=>child.stopped));
  voice.close();
});
