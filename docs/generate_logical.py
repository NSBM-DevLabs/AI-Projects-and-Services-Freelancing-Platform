"""Generate editable Draw.io ER/EER layout revision 3. Python 3 standard library only.
Run: python generate_eerd_rev3.py [output.drawio]
Schema and layout are maintained below; no SQL is executed.
"""
import xml.etree.ElementTree as ET
from pathlib import Path
import sys
# group, x, y, attributes; PK/FK/UQ denote keys, ? denotes nullable.
S={
'Role':(0,80,140,'PK RoleID|UQ RoleName|Description ?'),
'UserAccount':(0,430,140,'PK UserID|FK RoleID|FirstName|LastName|UQ Email|PasswordHash|PhoneNumber ?|Country ?|ProfileImageURL ?|Status|CreatedAt|UpdatedAt|LastLoginAt ?'),
'Freelancer':(0,800,140,'PK FreelancerID|FK UQ UserID|ProfessionalTitle ?|Biography ?|YearsOfExperience|PortfolioURL ?|IsAvailable|CreatedAt|UpdatedAt'),
'Client':(0,430,620,'PK ClientID|FK UQ UserID|ClientType|OrganizationName ?|Industry ?|WebsiteURL ?|Description ?|CreatedAt|UpdatedAt'),
'AICategory':(1,1530,140,'PK CategoryID|UQ CategoryName|Description ?|IsActive|CreatedAt|UpdatedAt'),
'AISkill':(1,1900,140,'PK SkillID|FK CategoryID|UQ SkillName|Description ?|IsActive|CreatedAt'),
'FreelancerSkill':(1,1160,140,'PK FK FreelancerID|PK FK SkillID|ProficiencyLevel|YearsOfExperience|AddedAt'),
'AIService':(1,1160,620,'PK ServiceID|FK FreelancerID|FK CategoryID|Title|Description|Price|DeliveryDays|ImageURL ?|Status|CreatedAt|UpdatedAt'),
'Project':(2,800,620,'PK ProjectID|FK ClientID|FK CategoryID|Title|Description|ProjectType|Budget|Deadline|Status|CreatedAt|UpdatedAt'),
'ProjectRequirement':(2,1900,620,'PK RequirementID|FK ProjectID|RequirementTitle|Description|IsMandatory|CreatedAt|UpdatedAt'),
'ProjectSkill':(2,1530,620,'PK FK ProjectID|PK FK SkillID|MinimumProficiency|IsMandatory'),
'ProjectStatusHistory':(2,80,620,'PK HistoryID|FK ProjectID|PreviousStatus ?|NewStatus|FK ChangedByUserID ?|ChangedAt'),
'Proposal':(3,430,1120,'PK ProposalID|FK ProjectID|FK FreelancerID|CoverLetter|ProposedAmount|EstimatedDeliveryDays|Status|SubmittedAt|UpdatedAt|DecisionAt ?'),
'ServiceRequest':(3,1160,1120,'PK RequestID|FK ClientID|FK ServiceID|Requirements|RequestedAmount|RequestedDeliveryDays|Status|RequestedAt|UpdatedAt|DecisionAt ?'),
'Assignment':(3,800,1120,'PK AssignmentID|FK UQ ProjectID|FK FreelancerID|FK ProposalID ?|FK RequestID ?|AgreedAmount|AssignedAt|DueAt|CompletedAt ?|Status|UpdatedAt'),
'Payment':(4,800,1600,'PK PaymentID|FK AssignmentID|UQ TransactionReference|Amount|PaymentMethod|Status|CreatedAt|PaidAt ?|RefundedAt ?|UpdatedAt'),
'Review':(4,430,1600,'PK ReviewID|FK AssignmentID|FK ReviewerUserID|Rating|Comment ?|CreatedAt|UpdatedAt'),
'Dispute':(4,1160,1600,'PK DisputeID|FK AssignmentID|FK RaisedByUserID|FK HandledByUserID ?|Subject|Description|Status|ResolutionNotes ?|CreatedAt|UpdatedAt|ResolvedAt ?')}
# parent, child, relationship, parent-end cardinality, child-end cardinality
R=[('Role','UserAccount','classifies','1','0N'),('UserAccount','Freelancer','freelancer profile','1','01'),('UserAccount','Client','client profile','1','01'),('AICategory','AISkill','classifies','1','0N'),('Freelancer','FreelancerSkill','has','1','0N'),('AISkill','FreelancerSkill','listed in','1','0N'),('Freelancer','AIService','offers','1','0N'),('AICategory','AIService','classifies','1','0N'),('Client','Project','owns','1','0N'),('AICategory','Project','classifies','1','0N'),('Project','ProjectRequirement','specifies','1','0N'),('Project','ProjectSkill','requires','1','0N'),('AISkill','ProjectSkill','requested in','1','0N'),('Project','ProjectStatusHistory','records','1','1N'),('UserAccount','ProjectStatusHistory','changes','01','0N'),('Project','Proposal','receives','1','0N'),('Freelancer','Proposal','submits','1','0N'),('Client','ServiceRequest','requests','1','0N'),('AIService','ServiceRequest','receives','1','0N'),('Project','Assignment','contract','1','01'),('Freelancer','Assignment','undertakes','1','0N'),('Proposal','Assignment','proposal origin','01','01'),('ServiceRequest','Assignment','request origin','01','01'),('Assignment','Payment','paid through','1','0N'),('Assignment','Review','reviewed in','1','02'),('UserAccount','Review','writes','1','0N'),('Assignment','Dispute','disputed in','1','0N'),('UserAccount','Dispute','raises','1','0N'),('UserAccount','Dispute','handles','01','0N')]
COL=['#DBEAFE','#EDE9FE','#CFFAFE','#FFEDD5','#DCFCE7']
MARK={'1':'ERmandOne','01':'ERzeroToOne','0N':'ERzeroToMany','1N':'ERoneToMany','02':'ERzeroToMany'}
W=270; ROW=25; HEAD=34


# Layout grid: each unit is 20 diagram pixels.
import heapq, itertools, json
from collections import defaultdict
POS={
 'Role':(5,8),'UserAccount':(26,8),'Freelancer':(51,8),'FreelancerSkill':(76,8),'AISkill':(101,8),'AICategory':(126,8),
 'ProjectStatusHistory':(5,39),'Client':(26,39),'Project':(51,39),'ProjectSkill':(76,39),'ProjectRequirement':(101,39),'AIService':(126,39),
 'Review':(5,70),'Dispute':(26,70),'Assignment':(51,70),'Proposal':(76,70),'ServiceRequest':(101,70),'Payment':(126,70)}
G=20; BW=16; MAXX=148; MAXY=96; HEAD=40; ROW=26
B={n:(x,y,BW,(HEAD+ROW*len(S[n][3].split('|'))+G-1)//G) for n,(x,y) in POS.items()}
DIR=[(1,0),(0,1),(-1,0),(0,-1)]
def ports(n):
 x,y,w,h=B[n]
 return [((x+i,y),(x+i,y-1),3) for i in range(2,w-1,2)]+[((x+i,y+h),(x+i,y+h+1),1) for i in range(2,w-1,2)]+[((x,y+i),(x-1,y+i),2) for i in range(2,h-1,2)]+[((x+w,y+i),(x+w+1,y+i),0) for i in range(2,h-1,2)]
def inside(p,b,pad=0):
 x,y,w,h=b; return x-pad<=p[0]<=x+w+pad and y-pad<=p[1]<=y+h+pad
def seg(a,b): return tuple(sorted((a,b)))
def route_all():
 blocked={(x,y) for x in range(2,MAXX-1) for y in range(5,MAXY-1) if any(inside((x,y),b) for b in B.values())}
 used=set(); occupied=set(); endpoints=set(); routes={}
 # Short links first, then long links; deterministic.
 order=sorted(range(len(R)),key=lambda i:sum(abs(POS[R[i][0]][j]-POS[R[i][1]][j]) for j in (0,1)))
 for i in order:
  a,b,*_=R[i]; starts=[p for p in ports(a) if p[0] not in endpoints and p[1] not in occupied]; ends=[p for p in ports(b) if p[0] not in endpoints and p[1] not in occupied]; goals={p[1]:p for p in ends}; q=[]; dist={}; prev={}; origins={}; counter=itertools.count()
  def heuristic(p): return min(abs(p[0]-g[0])+abs(p[1]-g[1]) for g in goals)
  for p,o,d in starts:
   k=(o,d); dist[k]=0; origins[k]=p; heapq.heappush(q,(heuristic(o),next(counter),0,k))
  finish=None
  while q:
   _,_,cost,k=heapq.heappop(q); p,d=k
   if cost!=dist[k]: continue
   if p in goals and d==(goals[p][2]+2)%4: finish=k; break
   for nd,(dx,dy) in enumerate(DIR):
    if nd==(d+2)%4: continue
    t=(p[0]+dx,p[1]+dy)
    if not (2<=t[0]<MAXX-1 and 5<=t[1]<MAXY-1) or t in blocked or seg(p,t) in used: continue
    # Existing crossings must be straight, never shared segments or bends.
    if p in occupied and nd!=d: continue
    if t in occupied and not (seg(t,(t[0]+dy,t[1]+dx)) in used and seg(t,(t[0]-dy,t[1]-dx)) in used): continue
    nk=(t,nd); nc=cost+1+(4 if nd!=d else 0)+(35 if t in occupied else 0)
    if nc<dist.get(nk,1e9):
     dist[nk]=nc; prev[nk]=k; origins[nk]=origins[k]; heapq.heappush(q,(nc+heuristic(t),next(counter),nc,nk))
  if finish is None: raise RuntimeError(f'No route {a} {b}')
  k=finish; path=[goals[k[0]][0],k[0]]
  while k in prev: k=prev[k]; path.append(k[0])
  path.append(origins[finish]); path.reverse(); endpoints.update((path[0],path[-1])); occupied.update(path[1:-1]); used.update(seg(u,v) for u,v in zip(path,path[1:])); routes[i]=path
 return routes
def compact(p):
 return [p[0]]+[p[i] for i in range(1,len(p)-1) if (p[i][0]-p[i-1][0],p[i][1]-p[i-1][1])!=(p[i+1][0]-p[i][0],p[i+1][1]-p[i][1])]+[p[-1]]
def generate(path):
 routes=route_all(); mx=ET.Element('mxfile',host='app.diagrams.net'); d=ET.SubElement(mx,'diagram',id='eer3',name='EER overview'); m=ET.SubElement(d,'mxGraphModel',grid='0',guides='1',page='1',pageWidth='3000',pageHeight='2400',pageScale='1',background='#FFFFFF'); root=ET.SubElement(m,'root'); ET.SubElement(root,'mxCell',id='0'); ET.SubElement(root,'mxCell',id='1',parent='0')
 def vertex(id,value,x,y,w,h,style,parent='1'):
  c=ET.SubElement(root,'mxCell',id=id,value=value,style=style,vertex='1',parent=parent); ET.SubElement(c,'mxGeometry',x=str(x),y=str(y),width=str(w),height=str(h),**{'as':'geometry'}); return c
 def text(id,value,x,y,w,h,size=16):
  return vertex(id,value,x,y,w,h,f'text;html=1;align=left;verticalAlign=top;whiteSpace=wrap;fontSize={size};fontColor=#334155;spacing=5;')
 text('title','<b style="font-size:42px">AI Projects &amp; Services Freelancing Platform</b><br>Enhanced entity–relationship model · Specification v1.1 · Layout revision 4',100,20,2800,100,24)
 for n,(x,y,w,h) in B.items():
  g,_,_,attrs=S[n]; vertex(n,n,x*G,y*G,w*G,h*G,f'swimlane;html=1;startSize={HEAD};horizontal=1;rounded=0;fillColor={COL[g]};swimlaneFillColor=#FFFFFF;strokeColor=#475569;fontColor=#0F172A;fontStyle=1;fontSize=19;collapsible=0;container=1;recursiveResize=0;')
  for j,a in enumerate(attrs.split('|')): vertex(n+'_'+str(j),a,0,HEAD+j*ROW,w*G,ROW,'text;html=1;align=left;verticalAlign=middle;spacingLeft=12;fontSize=16;fontColor=#172554;whiteSpace=wrap;strokeColor=none;fillColor=none;',n)
 def edge(id,a,b,points,style,value=''):
  c=ET.SubElement(root,'mxCell',id=id,value=value,style=style,edge='1',parent='1',source=a,target=b); geo=ET.SubElement(c,'mxGeometry',relative='1',**{'as':'geometry'}); arr=ET.SubElement(geo,'Array',**{'as':'points'});
  for x,y in points: ET.SubElement(arr,'mxPoint',x=str(x),y=str(y))
  return c
 for i,(a,b,label,ca,cb) in enumerate(R):
  p=routes[i]; x,y,w,h=B[a]; ex,ey=(p[0][0]-x)/w,(p[0][1]-y)/h; x,y,w,h=B[b]; ix,iy=(p[-1][0]-x)/w,(p[-1][1]-y)/h
  style=f'edgeStyle=none;noEdgeStyle=1;rounded=0;html=1;exitX={ex};exitY={ey};exitPerimeter=0;entryX={ix};entryY={iy};entryPerimeter=0;startArrow={MARK[ca]};endArrow={MARK[cb]};startFill=0;endFill=0;startSize=9;endSize=9;strokeColor=#526579;strokeWidth=1.6;jumpStyle=arc;jumpSize=8;'
  edge('rel'+str(i),a,b,[(x*G,y*G) for x,y in compact(p)[1:-1]],style)
 # Labels are numbered at their source ports; the full verb and multiplicities are in a separate key.
 # Place small labels outside all entity boxes and away from connector segments.
 allpoints={p for r in routes.values() for p in r}; labelboxes=[]
 for i,p in routes.items():
  found=None
  for u in p[1:-1]:
   for dx,dy in [(1,1),(-2,1),(1,-2),(-2,-2),(1,0),(-2,0),(0,1),(0,-2)]:
    x,y=u[0]+dx,u[1]+dy; bb=(x,y,1,1)
    if x<2 or y<7 or x>MAXX-3 or y>MAXY-3: continue
    if any(inside((xx,yy),bb) for xx,yy in allpoints): continue
    if any(not(x+1<bx or bx+bw<x or y+1<by or by+bh<y) for bx,by,bw,bh in list(B.values())+labelboxes): continue
    found=bb; break
   if found: break
  if not found: raise RuntimeError(f'No label position {i}')
  labelboxes.append(found); x,y,_,_=found
  vertex('label'+str(i),f'{i+1:02d}',x*G,y*G,G,G,'text;html=1;align=center;verticalAlign=middle;fontSize=17;fontStyle=1;fontColor=#334155;fillColor=#FFFFFF;strokeColor=none;spacing=0;')
 # Formal constraint insets, separated from physical FK paths.
 def mini(id,v,x,y,w=180,h=48,shape='rounded=0'):
  vertex(id,v,x,y,w,h,f'{shape};html=1;fillColor=#F8FAFC;strokeColor=#64748B;fontColor=#172554;fontSize=19;fontStyle=1;')
 def link(id,a,b,pts=()): edge(id,a,b,pts,'edgeStyle=none;noEdgeStyle=1;endArrow=none;startArrow=none;strokeColor=#64748B;strokeWidth=1.5;')
 text('specTitle','<b>Specialization · partial, disjoint</b>',100,1950,680,35,19)
 mini('su','UserAccount',300,2000); mini('sd','d',375,2070,30,30,'ellipse'); mini('sf','Freelancer',150,2150); mini('sc','Client',450,2150); link('s1','su','sd'); link('s2','sd','sf',[(390,2120),(240,2120)]); link('s3','sd','sc',[(390,2120),(540,2120)]); text('specNote','Single line = partial; d = disjoint. Role determines subtype. Admins and managers have neither profile.',100,2220,680,115,20)
 text('xorTitle','<b>Assignment origin · exactly one (XOR)</b>',850,1950,720,35,19)
 mini('xp','Proposal',870,2000); mini('xr','ServiceRequest',1190,2000); mini('xx','XOR',1080,2080,80,38,'ellipse'); mini('xa','Assignment',1030,2150); link('x1','xp','xx',[(960,2055),(1120,2055)]); link('x2','xr','xx',[(1280,2055),(1120,2055)]); link('x3','xx','xa'); text('xorNote','Exactly one accepted origin; proposal composite FK matches project and freelancer. Request path validated transactionally.',850,2220,700,115,20)
 text('rules','<b>Notation and business constraints</b><br>PK primary key · FK foreign key · UQ unique · ? nullable.<br>Circle = optional; bar = one; fork = many.<br>Review: 0..2 per assignment, one per participant; reviewee derived.<br>Proposal: UQ (ProjectID, FreelancerID); UQ (ProposalID, ProjectID, FreelancerID).<br>Proposal: filtered UQ ProjectID where Accepted.<br>Assignment: filtered UQ ProposalID and RequestID (non-null).<br>Review: UQ (AssignmentID, ReviewerUserID).<br>Review connector uses crow’s foot plus exact 0..2 in register.<br>USD · simulated payments · 10% derived commission · single-price services.',1620,1950,1250,420,20)
 # Dedicated relationship register on second page, with exact min/max.
 d2=ET.SubElement(mx,'diagram',id='register',name='Relationship register'); m2=ET.SubElement(d2,'mxGraphModel',grid='0',page='1',pageWidth='1800',pageHeight='2050',background='#FFFFFF'); root=ET.SubElement(m2,'root'); ET.SubElement(root,'mxCell',id='0'); ET.SubElement(root,'mxCell',id='1',parent='0')
 text('rt','<b style="font-size:30px">Relationship register</b><br>Numbered connectors on the overview · endpoint multiplicities',50,30,1700,90,22)
 names={'1':'1..1','01':'0..1','0N':'0..N','1N':'1..N','02':'0..2'}
 for i,(a,b,l,ca,cb) in enumerate(R):
  y=135+i*48; vertex('r'+str(i),f'<b>{i+1:02d}</b> &nbsp; {a} [{names[ca]}] &nbsp; — {l} — &nbsp; {b} [{names[cb]}]'+(' &nbsp; | composite FK: ProposalID, ProjectID, FreelancerID' if i==21 else ''),50,y,1700,44,f'text;html=1;align=left;verticalAlign=middle;spacingLeft=12;fontSize=21;fillColor={"#F1F5F9" if i%2==0 else "#FFFFFF"};strokeColor=none;')
 text('enforcement','<b>Conditional participation and integrity</b><br>Project history: insert/update trigger. Assignment: XOR CHECK; accepted origin and matching participants validated transactionally.<br>Profiles: role validation on registration and protected writes. Reviews: completed assignment, participant-only, unique assignment/reviewer.<br>Dispute handler: administrator only. Completed payments cannot exceed agreed amount; enforce transactionally.<br>Proposal referenced UQ (ProposalID, ProjectID, FreelancerID); UQ (ProjectID, FreelancerID).<br>Filtered uniqueness: accepted Proposal.ProjectID; non-null Assignment.ProposalID and RequestID.<br>Review UQ (AssignmentID, ReviewerUserID).',50,1550,1700,390,22)
 # Validate routes at unit resolution, exact ports and no shared segments.
 assert len(S)==len(B)==18 and len(R)==29
 for a,b in itertools.combinations(B.values(),2):
  x,y,w,h=a; X,Y,W,H=b; assert x+w<X or X+W<x or y+h<Y or Y+H<y
 seen=set(); cross=defaultdict(int)
 for i,p in routes.items():
  a,b,*_=R[i]; assert p[0] in [v[0] for v in ports(a)] and p[-1] in [v[0] for v in ports(b)]
  for u in p[1:-1]:
   assert not any(inside(u,bb) for bb in B.values()),(i,u); cross[u]+=1
  for u,v in zip(p,p[1:]):
   assert abs(u[0]-v[0])+abs(u[1]-v[1])==1; assert seg(u,v) not in seen; seen.add(seg(u,v))
 for page in mx.findall('diagram'):
  cells=page.findall('.//mxCell'); ids=[c.get('id') for c in cells]; assert len(ids)==len(set(ids)); assert all(c.get(k) in ids for c in cells for k in ('parent','source','target') if c.get(k))
 # Verify fixed label rectangles against every routed grid point and entity.
 assert all(y*G>=120 and (y+h)*G<1950 for x,y,w,h in labelboxes)
 assert all(120<=y*G<1950 for p in routes.values() for x,y in p)
 for a,b in itertools.combinations(labelboxes,2):
  x,y,w,h=a; X,Y,W,H=b; assert x+w<X or X+W<x or y+h<Y or Y+H<y
 for x,y,w,h in labelboxes:
  assert not any(inside(p,(x,y,w,h)) for p in allpoints)
  assert not any(not(x+w<bx or bx+bw<x or y+h<by or by+bh<y) for bx,by,bw,bh in B.values())
 # Native compressed Draw.io encoding: URI encoding, raw DEFLATE, base64.
 import base64,zlib,urllib.parse
 for page in mx.findall('diagram'):
  model=page.find('mxGraphModel'); raw=ET.tostring(model,encoding='unicode')
  encoded=urllib.parse.quote(raw,safe="~!*'()-._").encode('ascii')
  compressor=zlib.compressobj(wbits=-15); payload=base64.b64encode(compressor.compress(encoded)+compressor.flush()).decode('ascii')
  assert ET.tostring(ET.fromstring(urllib.parse.unquote(zlib.decompress(base64.b64decode(payload),-15).decode())),encoding='unicode')==raw
  page.remove(model); page.text=payload
 ET.ElementTree(mx).write(path,encoding='utf-8',xml_declaration=True)
 assert len(ET.parse(path).getroot().findall('diagram'))==2
 print(f'{len(S)} entities; {sum(len(v[3].split("|")) for v in S.values())} attributes; {len(R)} relationships; {sum(v>1 for v in cross.values())} isolated connector crossings; zero entity intersections or shared segments.')
 return routes,labelboxes
if __name__=='__main__': generate(Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).with_name('AIFreelance_EERD.drawio'))
