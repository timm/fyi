-- pandoc filter: Menzies dossier docx -> compact LaTeX
local ce = {}
for i = 4, 14 do ce['image' .. i] = true end
local seen = false
local str = pandoc.utils.stringify

function Image(el)
  local n = el.src:match('(image%d+)')
  if ce[n] then
    if seen then return {} end
    seen = true
    return pandoc.RawInline('latex', '\\input{classeval}')
  end
  if n == 'image2' then
    return pandoc.RawInline('latex',
      '\\begin{wrapfigure}{r}{2.9in}\\vspace{-10pt}\\includegraphics[width=2.9in]{media/image2.png}\\vspace{-10pt}\\end{wrapfigure}')
  end
  if n == 'image16' then return pandoc.RawInline('latex', '\\input{funding}') end
  local w = ({image1 = '100%', image15 = '3.2in'})[n]
  el.caption = {}
  el.attributes.height = nil
  if w then el.attributes.width = w end
  if n == 'image1' then return {el, pandoc.RawInline('latex', '\\clearpage')} end
  return el
end

function BlockQuote(el) return el.content end

-- \underline, not soul's \ul (which chokes on quotes)
function Underline(el)
  local out = pandoc.List({pandoc.RawInline('latex', '\\underline{')})
  out:extend(el.content)
  out:insert(pandoc.RawInline('latex', '}'))
  return out
end

-- zero-width / line-separator junk from Word
function Str(el)
  local s = el.text:gsub('\u{2028}', ' '):gsub('\u{FEFF}', ''):gsub('\u{200B}', '')
  local url, tail = s:match('^(https?://.-)([%.,;%)]*)$')
  if url then return {pandoc.Link(url, url), pandoc.Str(tail)} end
  if s ~= el.text then return pandoc.Str(s) end
end

-- web-form residue pasted into a table
function Plain(el)
  local s = str(el)
  if s == 'Top of Form' or s == 'Bottom of Form' then return {} end
end

function Table(el)
  if #el.colspecs ~= 1 then return nil end
  local out = {}
  local function rows(rs)
    for _, r in ipairs(rs) do
      for _, c in ipairs(r.cells) do
        for _, b in ipairs(c.contents) do out[#out + 1] = b end
      end
    end
  end
  rows(el.head.rows)
  for _, b in ipairs(el.bodies) do rows(b.head); rows(b.body) end
  return out
end

local function caps(s)
  -- ASCII classes: %l/%u are locale-dependent and misread UTF-8 bytes
  return #s > 5 and not s:match('[a-z]') and s:match('[A-Z][A-Z][A-Z]') and not s:match('%d')
end

function Blocks(bs)
  local out, run = pandoc.List(), nil
  for _, b in ipairs(bs) do
    if b.t == 'Header' and b.level >= 4 then
      if not run then run = pandoc.BulletList({}); out:insert(run) end
      run.content:insert({pandoc.Plain(b.content)})
    elseif b.t == 'Header' then -- Word heading styles used for body text
      run = nil
      out:insert(pandoc.Plain(b.content))
    else
      run = nil
      out:insert(b)
    end
  end
  return out
end

local function drop(s)
  return s:match('highlighted like this') or s:match('red denotes')
      or s == 'Top of Form' or s == 'Bottom of Form'
end

function Para(el)
  if drop(str(el)) then return {} end
end

-- top level only: ALL-CAPS paragraphs / one-item lettered lists are headings;
-- the opening block (up to the URL line) is the centered title
local opened = false
local small = {AND = 1, OF = 1, THE = 1, IN = 1, TO = 1, WITH = 1, FOR = 1, A = 1}
function titlecase(s)
  local n = 0
  return (s:gsub('%a+', function(w)
    n = n + 1
    if small[w] and n > 1 then return w:lower() end
    return w:sub(1, 1) .. w:sub(2):lower()
  end))
end

-- only bold text (plus trailing colon / spaces)
function allstrong(inl)
  local n = 0
  for _, x in ipairs(inl) do
    if x.t == 'Strong' then n = n + 1
    elseif not (x.t == 'Space' or x.t == 'LineBreak' or x.t == 'SoftBreak'
        or (x.t == 'Str' and x.text:match('^[:%s]*$'))) then return false end
  end
  return n > 0
end

local TITLEPAGE = [[
\begin{titlepage}\centering\vspace*{2.3in}
{\Huge\sffamily\bfseries DOSSIER\par}\vspace{8pt}
{\Large\bfseries For Year 2025--2026\par}\vspace{0.9in}
{\large\bfseries Tim Menzies\par}
{\large Professor\par Department of Computer Science\par North Carolina State University\par
Email: {\color{ncsured}\texttt{tjmenzie@csc.ncsu.edu}}\par
URL: {\color{ncsured}\texttt{http://timm.fyi}}\par}\vspace{0.3in}
{\large Last update: \today\par}
\end{titlepage}
\thispagestyle{plain}
]]

-- Headings, numbered by LaTeX as in the house style:
--   level 1  "II."      ALL-CAPS paragraph starting with a roman numeral
--   level 2  "II.A."    one-item lettered list in caps, or other ALL-CAPS paragraph
--   level 3  "II.A.1."  bold one-line paragraph (level 2 inside section I)
-- The docx's own "II." / "A." labels are stripped; LaTeX renumbers.
function Pandoc(doc)
  local out, title, skip, front = pandoc.List(), true, false, true
  local rest = pandoc.List()
  out:insert(pandoc.RawBlock('latex', TITLEPAGE))
  local function head(level, s)
    s = s:gsub('^%s*[IVX]+%.%s*', ''):gsub('%s*:%s*$', '')
    if not s:match('[a-z]') then s = titlecase(s) end
    return pandoc.Header(level, pandoc.Inlines(s))
  end
  for _, b in ipairs(doc.blocks) do
    local s = str(b)
    -- student comments section: omitted
    if s:match('^Student comments') then skip = true end
    if s:match('^Also, I have taught') then skip = false end
    if title then -- original title block: replaced by TITLEPAGE
      if s:match('URL:') then title = false end
      goto continue
    end
    if skip then goto continue end
    -- explicit page breaks of the docx (pandoc drops them). The others are:
    -- after the SFR image, before "3.Scholarly..." (below), before "B. IMPACT" (Makefile)
    if s:match('^Research funding %(') then
      out:insert(pandoc.RawBlock('latex', '\\par\\endgroup'))
    end
    if s:match('^Research funding %(') or s:match('^V%.%s') then
      out:insert(pandoc.RawBlock('latex', '\\clearpage'))
    end
    if b.t == 'Para' and caps(s) and #s > 14 and #s < 90 then
      if s:match('^%s*[IVX]+%.') then
        front = false
        b = head(1, s)
      elseif b.content[1].t == 'Strong' then
        b = head(3, s)
      else
        b = head(2, s)
      end
    elseif b.t == 'Para' and front and #s < 70 and s:match('^%d%.%s*%a.*:%s*$') then
      -- "3.Scholarly and creative activities:" etc: resume items, as headings;
      -- the first one starts a new page
      if s:match('^3%.') then out:insert(pandoc.RawBlock('latex', '\\clearpage')) end
      b = head(2, (s:gsub('^%d%.%s*', '')))
    elseif b.t == 'Para' and #s < 70 and allstrong(b.content) then
      b = head(front and 2 or 3, s)
    elseif b.t == 'OrderedList' and #b.content == 1 and b.content[1][1]
        and caps(str(b.content[1][1])) and #str(b.content[1][1]) < 90 then
      -- lettered one-item list: its first block is the heading, the rest is body
      local item = b.content[1]
      b = head(2, str(item[1]))
      for i = 2, #item do rest:insert(item[i]) end
    end
    out:insert(b)
    out:extend(rest)
    rest = pandoc.List()
    if front and s:match('image1%.png') or (b.t == 'Para' and b.content[1]
        and b.content[1].t == 'Image') then
      -- after the SFR page: open section I
      if front and not opened then
        opened = true
        out:insert(pandoc.Header(1, pandoc.Inlines('Summary')))
        -- the bio is one page in the docx: set it slightly smaller so it still is
        out:insert(pandoc.RawBlock('latex', '\\enlargethispage{2\\baselineskip}\\begingroup\\small'))
      end
    end
    ::continue::
  end
  doc.blocks = out
  return doc
end
