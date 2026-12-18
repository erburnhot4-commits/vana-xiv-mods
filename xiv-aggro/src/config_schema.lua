-- Generated whitelist from owning mod settings + explicit native layout fields.
return {
  {key="on",type="bool",label="XIV Aggro List",help="Shows recent hostile-action recipients. HP % is real; exact threat and current enemy target are unknown.",default=true},
  {key="max_rows",type="int",label="Max Rows",help="",default=8,min=1,max=10,step=1},
  {key="offset_x",type="int",label="X Offset",help="Negative counts from the right edge of the screen.",default=-210,min=-900,max=900,step=10},
  {key="offset_y",type="int",label="Y Offset",help="",default=180,min=0,max=1200,step=10},
  {key="scale",type="int",label="Aggro Scale",help="",default=100,min=50,max=200,step=10},
  {key="range",type="int",label="Maximum Range (yalms)",help="",default=50,min=5,max=100,step=5},
}
