"""Guest 101 variant of c05-pacing-audit/audit.py. Strict hotel-through-Express proof. No engine or user-save access."""
from pathlib import Path
import argparse, base64, hashlib, json, math, struct

TOTAL = [n*1000000 for n in (1,3,10,30,60,100,40,70,100)]
PRICES = dict(wide=85,speed=95,bag=75,tips=120,empty=65,shock=150)
HOTEL = {"tour-1.save":"58670a7f974231ea3be773006e8c94b59dabd220b6664086adca5d078ecf627b"}
NAMES = ["Sunrise Ballroom","Winter Garden","Ocean Terminal","Neon Arena","Orbital Pavilion",
         "Aurora Grand Finale","Ember Foundry","Tidal Observatory","Midnight Express"]

def need(ok, why):
    if not ok:
        raise ValueError(why)

def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def read(p):
    return json.loads(p.read_text(encoding="utf8"))

def checkpoint(root, event):
    info = event["info"]
    dest = info["dest"]
    path = root/"checkpoints"/dest
    need(path.is_dir() and not path.is_symlink(), "missing "+dest)
    files = {p.name:digest(p) for p in path.glob("tour-*.save")}
    need(files==info["sha256"] and files.keys() <= {"tour-0.save","tour-1.save"}, "checkpoint hash "+dest)
    states = []
    for name in files:
        head,body = (path/name).read_text(encoding="utf8").splitlines()
        need(hashlib.sha256(body.encode()).hexdigest()==head, "inner checksum "+dest)
        s = json.loads(body)
        need(s["version"]==1 and s["seq"]>0 and name==f'tour-{s["seq"]%2}.save', "save slot "+dest)
        # Optional Sunfire stamp may persist from Ember. This route never
        # buys the finish, so a FITTED marker would imply an unlogged purchase.
        mark=s.get("temper",0)
        need(type(mark) is int and (mark==0 or (mark==1 and s["stage"]>=6 and s["upgrades"]["shock"]==4
             and (s["stage"]>6 or s["removed"]>0))),"invalid or unpurchased temper")
        field = s["field"]
        if field:
            raw = base64.b64decode(field["columns"],validate=True)
            fmt = {1:"<27648I",2:"<48000H"}[field["version"]]
            need(field["total"]==TOTAL[s["stage"]] and field["seed"]==4819+s["stage"]*107
                 and sum(struct.unpack(fmt,raw))==field["live"]==field["total"]-s["removed"], "field conservation "+dest)
        else:
            need(s["removed"]==0, "empty checkpoint "+dest)
        states.append(s)
    states.sort(key=lambda s:s["seq"])
    if len(states)==2:
        need(states[1]["seq"]==states[0]["seq"]+1, "nonconsecutive save pair "+dest)
    if not states:
        need(dest=="entry-0","empty checkpoint "+dest)
        return dict(stage=0,seq=0,rank=0,motor=0,removed=0,bin=0,cash=0,tip_tenths=0,medals=0,
                    upgrades=dict.fromkeys(PRICES,0),elite=[0]*3,skills=[0]*3,laps=0),files
    return states[-1],files

def price(item,level,rank):
    need(0<=level<4,"tier overflow")
    if item=="motor":
        return 50 << (level+rank)
    steps = {"tips":[1,4,16,64],"shock":[1,6,36,160]}.get(item,[1,6,36,216])
    return PRICES[item]*steps[level]

# Independent story route layer. Do not project or discard extra events.
STORY_FILES = {"stamped-0", "sent-2", "coach-8"}
DIRECT = {"portrait":"portraits","claim_sent":"mail","coach_site":"service","coach_card":"cards","claim_reload":"reloads"}
ORDER = ["portrait"]*3 + ["stamped-0","claim_sent","sent-2","claim_reload"] + ["coach_site"]*3 + ["coach_card","coach-8","claim_reload","coach_card"]
CAPTIONS = ["A   ·   Room 101 ordered one party popper.","B   ·   Room 101 reported a flying monocle.","C   ·   Room 101 left a tip. A broom."]
CARD = "The conductor grins. “Claim 101? Your broom rode first class.” Hold right mouse for a stroke every half second."

def story_check(row,s,story,order,prev):
    kind,info,tick=row["event"],row["info"],row["tick"]
    stage=s["stage"]
    key=info["dest"] if kind=="files" else kind
    need(len(order)<len(ORDER) and key==ORDER[len(order)],"story order "+key)
    order.append(key)
    def near(x,z,radius):
        return math.hypot(row["x"]-x,row["z"]-z)<=radius
    if kind=="files":
        need(stage==int(key[-1]),"story checkpoint room")
        return
    group=story[DIRECT[kind]]
    if kind!="claim_reload":
        need(info["tick"]==tick, "story tick")
    if kind=="portrait":
        i=len(group)
        need(stage==0 and not s["bin"] and not s["claim_ticket"] and near(16.25,6.55*(i-1),0.081)
             and info["slot"]==i and info["mask"]==(1,3,7)[i] and info["caption"]==CAPTIONS[i],"portrait mask or text")
        s["claim_ticket"]=int(i==2)
        need(info["ticket"]==s["claim_ticket"] and info["bonus"] is (i==2 and s["removed"]<TOTAL[0]),"stamp/bonus")
        if i==2:
            need("Claim 101 stamped" in info["goal"],"claim objective")
    elif kind=="claim_sent":
        need(stage==2 and prev["event"]=="sale" and prev["info"]["mail"] and tick==prev["tick"] and s["claim_ticket"]==2
             and info["held"]==prev["info"]["held"] and info["paid"]==prev["info"]["due"]>0
             and info["message"]==f'Claim 101 sent to Express   ·   +${info["paid"]:,}',"mail receipt")
    elif kind=="claim_reload":
        need(stage==(2,8)[len(group)] and prev["event"]=="files" and info=={"generation":s["seq"]}
             and s["claim_ticket"]==2 and near(0,8,.01),"reload generation or room")
    elif kind=="coach_site":
        site=(0,2,1)[len(group)]
        x,z=[(-1.62,-4.6),(1.62,-4.6),(0,-8.5)][site]
        per=32+8*s["motor"]+6*s["upgrades"]["wide"]
        need(stage==8 and s["rank"]==5 and not s["removed"] and s["claim_ticket"]==2
             and info["site"]==site and info["cleared"]==640 and near(112+x,z,1.54)
             and math.ceil(640/per)==info["productive"]<=info["ticks"]<=140,"coach site")
    elif kind=="coach_card":
        replay=bool(group)
        need(stage==8 and not s["removed"] and s["rank"]==5 and s["claim_ticket"]==2
             and near(112,0 if replay else -17.2,.01 if replay else 1.65)
             and info["replay"] is replay and info["body"]==CARD and info["reward"]=="Piston every 0.5 s","coach callback")
    group.append(stage if kind=="claim_reload" else info)

def segment(root, miss, mutate=None):
    events = [json.loads(line) for line in (root/"events.jsonl").read_text(encoding="utf8").splitlines()]
    if mutate:
        mutate(events)
    for r in events:
        if r["event"]=="failed":
            raise ValueError(f'{root} FAILED at stage {r.get("stage")} tick {r["tick"]}: {r["info"]}')
    need(events[0]["tick"]==events[0]["room_tick"]==0 and events[0]["event"]=="setup" and events[-1]["event"]=="done", "incomplete event stream")
    summary = read(root/"summary.json")
    setup = events[0]["info"]
    need(setup["miss_first"] is miss and summary["miss_first"] is miss, "wrong --miss-first policy")
    need(summary["from"]==setup["from"] and summary["through"]==setup["through"],"summary/setup")
    need(summary["driver_sha"]==digest(root/"assisted.gd.txt"), "driver hash")
    first,last = summary["entry"],summary["through"]
    need(first==0 and last==8 and not miss and (root/"receipt.json").is_file(),"need full packaged story")
    story={key:[] for key in DIRECT.values()}
    order=[]
    need(0<=first<=last<=8 and len(summary["stages"])==last-first+1, "segment range")
    forged={r["tick"] for r in events if r["event"]=="discovery" and r["info"]=={"id":"forge","state":7}}
    prior = 0
    for r in events:
        tick=r["tick"]
        need(type(tick) is int and prior<=tick<360000 and abs(r["sim_s"]-tick/60)<1e-7,"bad tick or simulation clock")
        prior=tick
    i = 1
    if setup["from"]:
        need(events[i]["event"]=="files" and events[i]["tick"]==0 and events[i]["info"]["dest"]=="assisted"
             and events[i]["info"]["sha256"]==events[i+1]["info"]["sha256"], "source copy")
        i+=1
    else:
        need(first==0 and not events[i]["info"]["sha256"],"invalid fresh start")
    need(events[i]["event"]=="files" and events[i]["tick"]==events[i]["room_tick"]==0 and
         events[i]["info"]["dest"]==f"entry-{first}", "initial checkpoint")
    s,start_hash=checkpoint(root,events[i])
    need(s["stage"]==first and not s["laps"] and not s["removed"] and not s["bin"],"not a clean room entry")
    if first==0:
        need(start_hash==HOTEL and s["claim_ticket"]==0,"unrecognized starting profile")
    incoming=start_hash
    sales,buys,rooms=[],[],[]
    promoted=0
    start_tick=0
    def state(row):
        for key in ("stage","removed","cash","rank","motor","bin"):
            need(row[key]==s[key],f'{row["event"]} tick {row["tick"]} {key} expected {s[key]}, got {row[key]}')
        need(row["ticket"]==s["claim_ticket"],"ticket mismatch")
        level=s["rank"]
        storage=8 if s["stage"]>=5 else max(0,TOTAL[s["stage"]]//10000000-1)
        base=(200000+50000*s["motor"])*max(1<<level,storage+level)*(2 if s["skills"][2] else 1)
        need(row["capacity"]==base+base//4*s["upgrades"]["bag"] and 0<=s["bin"]<=row["capacity"]
             and row["total"]==TOTAL[s["stage"]] and s["cash"]>=0,"capacity, total or wallet")
    def snapshot(row):
        nonlocal incoming
        disk,files=checkpoint(root,row)
        need(disk.get("temper",0)>=s.get("temper",0),"lost temper stamp")
        s["temper"]=disk.get("temper",0)
        dest=row["info"]["dest"]
        need(disk["claim_ticket"]==s["claim_ticket"], "checkpoint claim "+dest)
        if dest.startswith("entry-") or dest=="sent-2":
            prev=f'tour-{s["seq"]%2}.save'
            need(disk["seq"]==s["seq"]+1 and files[prev]==incoming[prev],"checkpoint continuity "+dest)
        incoming=files
        if dest in ("stamped-0","end-0"):
            need(disk["field"]["gallery_mask"]==7 and disk["field"]["lost_key"] and
                 disk["field"]["gallery_bonus"] is (dest=="stamped-0" and s["removed"]<TOTAL[0]),"gallery checkpoint")
        if dest in ("coach-8","end-8"):
            need(disk["field"]["service"]==[0,0,0,True],"coach checkpoint")
        for k in ("stage","rank","motor","cash","tip_tenths","removed","bin","elite","medals","skills","upgrades","laps"):
            need(s[k]==disk[k],f'{row["info"]["dest"]} disk {k}')
        need(disk["seq"]>s["seq"],"stale checkpoint")
        s["seq"]=disk["seq"]
    state(events[i])
    i+=1
    for stage in range(first,last+1):
        target=TOTAL[stage]
        thresholds=dict(quota=target if stage in (5,8) else target*7//10,tail95=target*95//100,clear=target)
        rank=s["rank"]
        need(rank==min(5,stage) and sum(s["skills"])==rank and s["skills"][2]<2,"entry rank")
        cash,carry=s["cash"],s["tip_tenths"]
        award=key_tick=0
        q_count=productive=q_scraps=gross=spent=held_count=0
        sale_n,buy_n=len(sales),len(buys)
        marks={}
        crossed={}
        branch=next(j for j,n in enumerate(s["skills"]) if n<2) if rank<5 else -1
        gate=None
        advanced=False
        end=False
        choices=[]
        need(events[i]["event"]=="entry" and events[i]["tick"]==start_tick,"missing room entry")
        while True:
            r=events[i]
            i+=1
            kind,info,tick=r["event"],r["info"],r["tick"]
            rt=tick-start_tick
            need(0<=rt<90000 and rt==r["room_tick"],f"room tick {stage}")
            if kind=="files" and info["dest"]==f"entry-{stage+1}":
                need(stage<8 and gate and not advanced and choices==[("_confirm",[branch]),("_advance",[branch])],"gate choice")
                if branch>=0:
                    promoted+=1
                    s["skills"][branch]+=1
                    s.update(rank=rank+1,motor=0,cash=0,tip_tenths=0)
                s.update(stage=stage+1,removed=0)
                snapshot(r)
                advanced=True
            elif kind in ("promotion","ordinary"):
                need(advanced and info["branch"]==branch and kind==("promotion" if branch>=0 else "ordinary")
                     and events[i-2]["event"]=="files","promotion event")
            elif kind=="stage_completed":
                need(gate and end and bool(award)==bool(key_tick) and (stage==8 or (advanced and events[i-2]["event"] in ("ordinary","promotion"))),"incomplete exit")
            else:
                need(not advanced and (not gate or kind=="button"), "unexpected event after gate")
                delta=r["removed"]-s["removed"]
                need(0<=delta and r["removed"]<=TOTAL[stage], "invalid collected count")
                if delta:
                    need(kind in ("q","quota","tail95","clear","sale","discovery","inspection"), "unexplained pickup")
                s["removed"]+=delta
                s["bin"]+=delta
                need(s["bin"]<=r["capacity"],"bag overflow")
                if s["removed"]==TOTAL[stage]:
                    s["medals"]|=1<<stage
                for name,n in thresholds.items():
                    if s["removed"]>=n:
                        crossed.setdefault(name,rt)
                if kind=="entry":
                    need(rt==0 and not s["removed"] and info==dict(kit=s["upgrades"],skills=s["skills"],elite=s["elite"],target=target),"entry kit")
                elif kind=="inspection":
                    need(not award,"duplicate key fee")
                    award=25<<rank
                    need(info==dict(key_income=award),"guest key award")
                    s["cash"]+=award
                elif kind=="discovery" and info["id"]=="key":
                    need(award and info["state"] is True and not key_tick,"key inspection")
                    key_tick=tick
                elif kind=="mastery":
                    j=info["branch"]
                    need(rank==5 and j in range(3) and s["elite"][j]<3 and sum(s["elite"])<s["medals"].bit_count(),"mastery")
                    s["elite"][j]+=1
                    need(info["level"]==s["elite"][j],"mastery tier")
                elif kind=="button":
                    if gate:
                        choices.append((info["id"],info["args"]))
                elif kind=="q":
                    q_count+=1
                    swept=info["swept"]
                    cost=(16 if s["elite"][2] else 32)-2*s["upgrades"]["shock"]
                    need(info["tier"]==s["upgrades"]["shock"] and 0<=swept<=delta and info["charge"]>=cost,"Q tier or yield")
                    need(info["left"]==info["charge"]-cost*int(swept>0) or
                         (stage==6 and tick in forged and swept>0 and info["left"]==cost),"Q charge")
                    productive+=int(swept>0)
                    q_scraps+=swept
                elif kind=="sale":
                    units=s["removed"]//1000-held_count//1000
                    due,s["tip_tenths"]=divmod(units*(10+s["upgrades"]["tips"])+s["tip_tenths"],10)
                    mail=stage==2 and not held_count
                    need(s["bin"]>0 and info==dict(held=s["bin"],due=due,mail=mail) and info["mail"] is mail,"sale amount or route")
                    if mail:
                        need(s["claim_ticket"]==1 and math.hypot(r["x"]+12.41,r["z"]+1.83)<=2.5,"west mail")
                        s["claim_ticket"]=2
                    else:
                        need(math.hypot(r["x"],r["z"]-10.17)<=2.48,"station sale")
                    s["cash"]+=due
                    gross+=due
                    held_count+=s["bin"]
                    sales.append([tick,s["removed"],s["bin"],due,s["cash"]])
                    s["bin"]=0
                elif kind=="buy":
                    item=info["id"]
                    tiers=s if item=="motor" else s["upgrades"]
                    charge=price(item,tiers[item],rank)
                    need(events[i-2]["event"]=="button" and events[i-2]["info"]["id"]==item and
                         info["tier"]==tiers[item]+1 and info["debit"]==charge,"purchase tier or fee")
                    s["cash"]-=charge
                    spent+=charge
                    tiers[item]+=1
                    buys.append([tick,item,charge,s["cash"]])
                elif kind in thresholds:
                    need(kind not in marks and crossed.get(kind)==rt,"threshold "+kind)
                    marks[kind]=rt
                elif kind in DIRECT or (kind=="files" and info["dest"] in STORY_FILES):
                    need(not end and (kind!="portrait" or key_tick),"premature story event")
                    story_check(r,s,story,order,events[i-2])
                    if kind=="files":
                        snapshot(r)
                elif kind=="files":
                    need(not end and info["dest"]==f"end-{stage}","end checkpoint")
                    snapshot(r)
                    end=True
                elif kind=="gate":
                    need(end and s["removed"]==held_count>=target and not s["bin"] and
                         info==dict(branch=branch,kit=s["upgrades"],skills=s["skills"],elite=s["elite"]),"gate ledger")
                    gate=r
                else:
                    need(kind in ("discovery","inspection"),"unexpected "+kind)
            state(r)
            if kind=="stage_completed":
                break
            if kind=="gate":
                outcarry=s["tip_tenths"]
        need(marks==crossed==info["threshold_ticks"] and info==summary["stages"][stage-first] and
             info["stage"]==stage and info["branch"]==branch and info["ticks"]==rt>0 and
             abs(info["active_s"]-rt/60)<1e-7 and gate["tick"]==tick,"stage summary")
        need(info["casts"]==q_count and info["productive_q"]==productive and
             info["sales"]==len(sales)-sale_n and info["purchases"]==len(buys)-buy_n and
             0<=info["empty"]<=info["pull_opportunities"]<=rt,"stage counts")
        rooms.append(dict(stage=stage,name=NAMES[stage],rank_in=rank,rank_out=s["rank"],branch=branch,
                          ticks=rt,active_s=rt/60,threshold_ticks=marks,
                          last_5_s=(marks["clear"]-marks["tail95"])/60 if "clear" in marks else None,
                          sold=held_count,cash_in=cash,gross=gross,key_fee=award,spent=spent,cash_gate=gate["cash"],
                          cash_reset=gate["cash"] if branch>=0 else 0,tip_in=carry,tip_gate=outcarry,
                          sales=info["sales"],purchases=info["purchases"],q_casts=q_count,q_productive=productive,
                          q_scraps=q_scraps,q_share=q_scraps/held_count,checkpoint_seq=s["seq"],temper=s.get("temper",0)))
        start_tick=tick
    need(order==ORDER and summary["story"]==story,"story completeness")
    done=events[i]
    state(done)
    totals=summary["totals"].copy()
    need(done["room_tick"]==rooms[-1]["ticks"] and i==len(events)-1 and done["tick"]==totals["ticks"]==start_tick and done["info"]==totals
         and abs(summary["sim_s"]-start_tick/60)<1e-7 and summary["promotions"]==promoted
         and summary["rank"]==s["rank"] and summary["sales"]==sales and summary["buys"]==buys,"totals")
    for k,v in totals.items():
        need(math.isclose(v,sum(stage[k] for stage in summary["stages"]),abs_tol=1e-7),"totals "+k)
    need(summary["native_frames"]==(start_tick+totals["planned_paused_frames"] if setup["native"] else 0),"rendered frames")
    meta=dict(run=str(root),entry=first,through=last,source=setup["from"],start=start_hash,exit=incoming,
              driver_sha=summary["driver_sha"],events_sha=digest(root/"events.jsonl"),native=setup["native"],low=setup["low"],
              policy=setup["policy"],native_frames=summary["native_frames"],planned_paused_frames=totals["planned_paused_frames"])
    log=(root/"godot.log").read_text(encoding="utf8",errors="replace")
    need("ASSISTED FAILED" not in log and "ERROR:" not in log and
         log.count("ASSISTED SPLIT PASS")==len(rooms) and
         f"ASSISTED PASS ticks={start_tick} promotions={promoted}" in log, "completion log")
    if (root/"receipt.json").exists():
        meta["receipt_sha"]=digest(root/"receipt.json")
        receipt=read(root/"receipt.json")
        need(receipt["route"]=="assisted" and receipt["assisted"] and receipt["source_unchanged"] and receipt["exit"]==0
             and receipt["native"]==setup["native"] and receipt["miss_first"]==miss and receipt["through"]==last
             and receipt["preset"]==("low" if setup["low"] else "normal")
             and receipt["probe"].lower()==summary["driver_sha"] and receipt["simulated_s"]==summary["sim_s"]
             and {k:v.lower() for k,v in receipt["copies"].items()}==start_hash, "package receipt")
        if setup["native"]:
            need(receipt["private_desktop"] and receipt["foreground_samples"]>0 and receipt["clip_same"]
                 and receipt["wall_s"]+1>=summary["sim_s"] and receipt["dropped"]==0 and receipt["frames"]>0,
                 "native protection or pacing")
        meta.update(package=receipt["sha256"],revision=receipt["revision"],wall_s=receipt["wall_s"])
    else:
        need(not setup["native"],"missing native receipt")
    meta["story"]=story
    return rooms,meta

def audit(root):
    rooms,meta=segment(root,False)
    need([r["stage"] for r in rooms]==list(range(9)), "need full story")
    complete=True
    promotions=sum(r["branch"]>=0 for r in rooms)
    need(rooms[0]["rank_in"]+promotions==rooms[-1]["rank_out"] and (not complete or promotions==5),"promotion count")
    totals={k:sum(r[k] for r in rooms) for k in ("ticks","sold","sales","gross","key_fee","spent","cash_reset",
                                              "purchases","q_casts","q_productive","q_scraps")}
    totals.update(active_s=totals["ticks"]/60,q_share=totals["q_scraps"]/totals["sold"],promotions=promotions,
                  cash_out=rooms[-1]["cash_gate"]-rooms[-1]["cash_reset"])
    need(rooms[0]["cash_in"]+totals["gross"]+totals["key_fee"]-totals["spent"]-totals["cash_reset"]==totals["cash_out"],
         "wallet reconciliation")
    need(totals["sold"]==414000000, "414M main contract sales")
    return dict(complete=complete,miss_first=False,origin="hotel",
                segments=[meta],rooms=rooms,totals=totals,
                limits=["Assisted 60 Hz fixed gameplay deltas. Active time excludes menus, loading and human decisions.",
                        "Q share is logged immediate Q yield divided by sold scraps. No per-frame pickup log.",
                        "Last 5% is elapsed time between the first >=95% and 100% ticks, including any intervening trips.",
                        "Tip carry is in tenths of a dollar. Key fee is a separate credit. Prestige resets cash, motor and carry.",
                        "Build identity from receipts only. No GPU, human pacing, rendered feedback or listening claims."])

def controls(root):
    # Mutate only freshly parsed event dictionaries, never a retained receipt.
    cases=[
        ("sale","due",201,"sale amount or route"),
        ("sale","mail",True,"sale amount or route"),
        ("inspection","key_income",26,"guest key award"),
        ("buy","debit",0,"purchase tier or fee"),
        ("portrait","mask",7,"portrait mask or text"),
        ("claim_sent","paid",0,"mail receipt"),
        ("claim_reload","generation",0,"reload generation or room"),
        ("coach_site","cleared",641,"coach site"),
        ("coach_card","body","Ordinary cam","coach callback"),
        ("coach_card","replay",False,"coach callback"),
        ("files","sha256",{},"checkpoint hash sent-2"),
        ("claim_reload","cash",0,"cash expected"),
        ("claim_reload","ticket",0,"ticket mismatch"),
        ("done","removed",99999999,"removed expected")
    ]
    for kind,key,bad,reason in cases:
        def damage(rows):
            matches=[r for r in rows if r["event"]==kind and (kind!="files" or r["info"]["dest"]=="sent-2")]
            row=matches[-1 if key=="replay" else 0]
            dest=row if key in ("cash","ticket","removed") else row["info"]
            need(dest[key]!=bad,"inert mutation")
            dest[key]=bad
        try:
            segment(root,False,damage)
        except ValueError as exc:
            need(reason in str(exc),f"unexpected control rejection {kind} {key}: {exc}")
        else:
            raise ValueError(f"accepted corruption {kind} {key}")
    return len(cases)

def main():
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("runs",type=Path,nargs=1,help="one full Guest 101 run")
    cli.add_argument("--controls",action="store_true",help="also reject synthetic corruptions in memory")
    cli.add_argument("--output",type=Path,help="also write detailed JSON to a new file")
    a=cli.parse_args()
    try:
        result=audit(a.runs[0])
        if a.controls:
            result["rejected_controls"]=controls(a.runs[0])
            print("Rejected in-memory controls:",result["rejected_controls"])
        if a.output:
            with a.output.open("x",encoding="utf8") as stream:
                json.dump(result,stream,indent=2,allow_nan=False)
    except (KeyError,ValueError,IndexError,TypeError,OSError,struct.error,ArithmeticError) as error:
        cli.exit(1,"REJECTED "+str(error)+"\n")
    print("stage | rank | active s | last 5% s | sales $ | key $ | spent $ | gate $ | tip /10 | Q %")
    for r in result["rooms"]:
        tail="--" if r["last_5_s"] is None else "%.2f"%r["last_5_s"]
        print("%d | %d>%d | %.2f | %s | %d | %d | %d | %d | %d | %.2f"%
              (r["stage"],r["rank_in"],r["rank_out"],r["active_s"],tail,r["gross"],r["key_fee"],
               r["spent"],r["cash_gate"],r["tip_gate"],100*r["q_share"]))
    print("FULL" if result["complete"] else "FRAGMENT",result["origin"],"perfect",result["totals"])
    print("Guest 101 | stamps 1,3,7 | mail $%d | coach 1920 separate | reloads 2,8 | cam replay verified"%result["segments"][0]["story"]["mail"][0]["paid"])
    print("Assisted fixed-step gameplay only. No human pacing or rendering claims.")

if __name__=="__main__":
    main()
