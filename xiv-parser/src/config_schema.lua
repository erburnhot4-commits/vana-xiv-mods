-- Generated whitelist from owning mod settings + explicit native layout fields.
return {
  {key="history",type="bool",label="Record Action History",help="Opt-in; 256 distinct action/result groups. Off avoids extra combat history work.",default=false},
  {key="on",type="bool",label="XIV Observed Parser HUD",help="Visual toggle only; use //xdp pause to pause collection.",default=false},
  {key="max_rows",type="int",label="HUD Row Limit",help="",default=8,min=1,max=18,step=1},
  {key="scale",type="int",label="Parser Scale",help="",default=100,min=50,max=200,step=10},
  {key="offset_x",type="int",label="Horizontal Offset",help="",default=600,min=0,max=2400,step=10},
  {key="offset_y",type="int",label="Vertical Offset",help="",default=200,min=0,max=1600,step=10},
  {key="idle",type="int",label="End After Idle Seconds",help="",default=15,min=5,max=120,step=5},
  {key="autoreset",type="bool",label="Reset On Next Encounter",help="Ended totals remain until new hostile activity. Off accumulates active intervals; does not count idle gaps.",default=true},
  {key="combine_pets",type="bool",label="Combine Known Pets With Owners",help="",default=true},
  {key="separate_sc",type="bool",label="Separate Skillchain Display Row",help="Redistributes observed SC damage; never duplicates it.",default=false},
  {key="separate_mb",type="bool",label="Separate Magic Burst Display Row",help="Explicit MB message damage only; no timing/element inference.",default=false},
  {key="healing",type="bool",label="Track Reported HP Restoration",help="",default=true},
  {key="hps",type="bool",label="Sort By Reported HPS",help="",default=false},
  {key="self_only",type="bool",label="Show Only Self And Known Pets",help="",default=false},
  {key="target_only",type="bool",label="Collect Only Current Enemy Target",help="Collection filter, not retroactive. No target means no enemy results.",default=false},
}
