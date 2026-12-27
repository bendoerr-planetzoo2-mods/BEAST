{ ReadGenes(animals.GetGenes, entity), called from Lua: the genes of an animal in the open zoo.
  Returns three integers, or nothing if any step looks unfamiliar:
    color       the color morph gene's 12 letters, 2 bits each (A = 0), the first one lowest
    low, high   the 60 letters of the other five genes, 30 in each. GetGenes gives four of them, to check against
  ReadGenes writes nothing but its results, to Lua's stack.

  Offsets are from build 1.0.15.1072384. GetGenes is a Lua closure over the game's function and
  its animals object. That function's code names the one that finds an animal's record. }
library beastgenes;
{$mode objfpc}
uses Windows;

const
  { Lua 5.3 as the game builds it }
  TV_SIZE = $18; TV_TYPE = $10; STATE_TOP = $10; STATE_CALL = $20;
  CLOSURE_COUNT = 10; CLOSURE_UPVALUES = $20; USERDATA_BODY = $30;
  T_INTEGER = $13; T_CFUNCTION = $16; T_LUACLOSURE = $46; T_USERDATA = $47;
  { an animal's record }
  GENES = $1E; GENES_COUNT = 60; COLOR = $5F; COLOR_COUNT = 12; RECORD_SIZE = COLOR + COLOR_COUNT;

type
  TFindRecord = function(manager: Pointer; entity: Int64): PByte;
  TValue = array[0..TV_SIZE - 1] of Byte;

{ False if the memory can't be read }
function Copy(source: Pointer; out target; size: PtrUInt): Boolean;
var got: PtrUInt;
begin
  Result := ReadProcessMemory(GetCurrentProcess, source, @target, size, got) and (got = size);
end;

function PointerAt(source: PByte): PByte;
begin
  if not Copy(source, Result, SizeOf(Result)) then Result := nil;
end;

var
  knownCode: PByte = nil;
  findRecord: TFindRecord = nil;
  managerField: Byte = 0;

{ In the game's function: mov rcx,[rsi+field]; mov rdx,rdi; call findRecord; then movups xmm0,[rax+GENES] }
procedure Learn(code: PByte);
var b: array[0..$1FF] of Byte; i, k: LongInt;
begin
  knownCode := code; findRecord := nil;
  if not Copy(code, b, SizeOf(b)) then Exit;
  for i := 0 to $180 do
    if (b[i] = $48) and (b[i+1] = $8B) and (b[i+2] = $4E) and (b[i+3] < $80) and (b[i+4] = $48) and (b[i+5] = $8B) and (b[i+6] = $D7) and (b[i+7] = $E8) then
      for k := i + 12 to i + 44 do
        if (b[k] = $0F) and (b[k+1] = $10) and (b[k+2] = $40) and (b[k+3] = GENES) then
        begin
          managerField := b[i+3];
          findRecord := TFindRecord(code + i + 12 + PLongInt(@b[i+8])^);
          Exit;
        end;
end;

function Upvalue(closure: PByte; index: LongInt; wanted: LongInt): PByte;
var v: TValue;
begin
  Result := nil;
  if Copy(PointerAt(PointerAt(closure + CLOSURE_UPVALUES + 8 * index)), v, SizeOf(v)) and (PLongInt(@v[TV_TYPE])^ = wanted) then
    Result := PPointer(@v)^;
end;

function Pack(letters: PByte; count: LongInt): Int64;
begin
  Result := 0;
  while count > 0 do begin Dec(count); Result := Result shl 2 or letters[count]; end;
end;

function ReadGenes(state: PByte): LongInt;
var
  args, top, closure, code, animals, manager, found: PByte;
  rec: array[0..RECORD_SIZE - 1] of Byte;
  results: array[0..2] of Int64;
  test: Int64;
  i: LongInt;
begin
  Result := 0;
  top := PPointer(state + STATE_TOP)^;
  args := PPointer(PPointer(state + STATE_CALL)^)^ + TV_SIZE;
  if (args + 2 * TV_SIZE > top) or (PLongInt(args + TV_TYPE)^ <> T_LUACLOSURE) or (PLongInt(args + TV_SIZE + TV_TYPE)^ <> T_INTEGER) then Exit;

  closure := PPointer(args)^;
  if closure[CLOSURE_COUNT] < 2 then Exit;
  code := Upvalue(closure, 0, T_CFUNCTION);
  animals := Upvalue(closure, 1, T_USERDATA);
  if (code = nil) or (animals = nil) then Exit;
  if code <> knownCode then Learn(code);
  if findRecord = nil then Exit;

  animals := PointerAt(animals + USERDATA_BODY);
  if animals = nil then Exit;
  manager := PointerAt(animals + managerField);
  if (manager = nil) or not Copy(manager, test, SizeOf(test)) then Exit;

  { for an unknown animal the game returns an empty record, the same one it returns for entity 0 }
  found := findRecord(manager, PInt64(args + TV_SIZE)^);
  if (found = findRecord(manager, 0)) or not Copy(found, rec, SizeOf(rec)) then Exit;
  for i := GENES to GENES + GENES_COUNT - 1 do if rec[i] > 3 then Exit;
  for i := COLOR to COLOR + COLOR_COUNT - 1 do if rec[i] > 3 then Exit;

  results[0] := Pack(@rec[COLOR], COLOR_COUNT);
  results[1] := Pack(@rec[GENES], GENES_COUNT div 2);
  results[2] := Pack(@rec[GENES + GENES_COUNT div 2], GENES_COUNT div 2);
  for i := 0 to 2 do
  begin
    PInt64(top + i * TV_SIZE)^ := results[i];
    PLongInt(top + i * TV_SIZE + TV_TYPE)^ := T_INTEGER;
  end;
  PPointer(state + STATE_TOP)^ := top + 3 * TV_SIZE;
  Result := 3;
end;

exports ReadGenes;

begin
end.
