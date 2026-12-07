<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:car="urn:yale:canonical-archival-record:1" xmlns:m="urn:yale:bulk-import-workflow:local" xmlns="http://www.loc.gov/MARC21/slim" exclude-result-prefixes="#all">
  <xsl:variable name="m:marc" select="doc('../../vocabularies/marc.xml')/marc"/>
  <xsl:param name="cataloging-agency-code" as="xs:string" select="''"/>
  <xsl:function name="m:sf" as="element()?">
    <xsl:param name="code"/><xsl:param name="value"/>
    <xsl:if test="normalize-space($value)"><subfield code="{$code}"><xsl:value-of select="$value"/></subfield></xsl:if>
  </xsl:function>
  <xsl:function name="m:df" as="element()?">
    <xsl:param name="tag"/><xsl:param name="indicators" as="xs:string"/><xsl:param name="fields" as="element()*"/>
    <xsl:if test="$fields"><datafield tag="{$tag}" ind1="{substring($indicators,1,1)}" ind2="{substring($indicators,2,1)}"><xsl:sequence select="$fields"/></datafield></xsl:if>
  </xsl:function>

  <!-- A display name is not an agent record. Split only an unambiguous trailing life-date. -->
  <xsl:function name="m:marc-heading" as="element()+">
    <xsl:param name="p" as="element()"/>
    <xsl:variable name="name" select="normalize-space(($p/car:part[1],$p)[1])"/>
    <xsl:variable name="dated" select="($p/@name-type='person' or $p/self::car:persname) and matches($name,', [0-9]{4}-([0-9]{4})?\.?$')"/>
    <xsl:variable name="parts" select="map{'uniform_title':'t','genre_form':'v','style_period':'v','topical':'x','cultural_context':'x','temporal':'y','geographic':'z'}"/>
    <xsl:variable name="untyped" select="$p/car:part[position() gt 1][empty($parts(string(@type)))]"/>
    <xsl:choose><xsl:when test="$untyped"><xsl:sequence select="m:sf('a',string-join($p/car:part,' -- '))"/></xsl:when>
      <xsl:when test="$dated">
      <xsl:sequence select="m:sf('a',replace($name,', [0-9]{4}-([0-9]{4})?\.?$',',')), m:sf('d',replace($name,'^.*, ([0-9]{4}-[0-9]*)\.?$','$1.'))"/>
    </xsl:when><xsl:otherwise>
      <xsl:sequence select="m:sf('a',if (($p/self::car:persname or $p/self::car:origination) and not(matches($name,'[.?!]$'))) then $name || '.' else $name)"/>
    </xsl:otherwise></xsl:choose>
    <xsl:for-each select="$p/car:part[position() gt 1][empty($untyped)]"><xsl:sequence select="m:sf($parts(string(@type)),.)"/></xsl:for-each>
    <xsl:sequence select="m:sf('0',$p/@authfilenumber),m:sf('e',$p/@role)"/>
  </xsl:function>

  <xsl:template name="m:canonical-to-marc21">
    <xsl:param name="record" as="element(car:record)"/>
    <xsl:for-each select="$record/car:resource">
      <xsl:variable name="id" select="car:identifier[@kind='local'][1]"/>
      <xsl:variable name="fa" select="car:finding-aid"/>
      <xsl:variable name="repo" select="car:repository"/>
      <xsl:variable name="local" select="m:vocab('repositories')?repositories?*[(?long,?short)=normalize-space($repo)][1]"/>
      <xsl:variable name="agency" select="($cataloging-agency-code[normalize-space()],$repo/@code[normalize-space()])[1]"/>
      <xsl:variable name="country" select="$m:marc/country[@iso=$repo/@country]/@marc"/>
      <xsl:variable name="langs" select="distinct-values(car:language/@code[normalize-space()])"/>
      <xsl:variable name="dates" select="(car:date[not(@type='bulk')][1],car:date[@type='bulk'][1])"/>
      <xsl:variable name="coded-date" select="$dates[@normal][1]"/>
      <xsl:variable name="years" select="$coded-date/@normal ! tokenize(.,'/') ! substring(.,1,4)"/>
      <!-- 008/06–14 uses nine fill characters when no structured year was supplied. -->
      <xsl:variable name="date-span" select="if (empty($years)) then '|||||||||' else
        (if ($coded-date/@type='bulk') then 'k' else 'i') || $years[1] || $years[last()]"/>
      <xsl:variable name="creators" select="car:origination[@kind='creator']"/>
      <xsl:variable name="fields" as="element()*">
        <xsl:sequence select="m:df('035','  ',m:sf('a',$fa/@bib-id)),m:df('035','  ',m:sf('9',$fa/@ead-id))"/>
        <xsl:if test="$agency"><xsl:sequence select="m:df('040','  ',(m:sf('a',$agency),m:sf('b',$fa/@language),m:sf('c',$agency),m:sf('e',$m:marc/@rules)))"/></xsl:if>
        <xsl:sequence select="m:df('041','  ',$langs ! m:sf('a',.)),m:df('044','  ',m:sf('a',$country)),m:df('099','  ',m:sf('a',$id))"/>
        <xsl:for-each select="$creators">
          <xsl:variable name="corporate" select="@name-type='corporate'"/>
          <xsl:sequence select="m:df((if (position()=1) then '1' else '7') || (if ($corporate) then '10' else '00'),
            (if ($corporate) then '2' else if (@name-type='family') then '3' else '1') || ' ',m:marc-heading(.))"/>
        </xsl:for-each>
        <xsl:sequence select="m:df('245',if ($creators) then '10' else '00',(m:sf('a',normalize-space(car:title[1]) || (if ($dates) then ',' else '')),
          $dates ! m:sf(if (@type='bulk') then 'g' else 'f',car:display)))"/>
        <xsl:for-each select="car:extent[not(@kind='carrier' and preceding-sibling::*[1][self::car:extent[not(@kind='carrier')]])]">
          <xsl:variable name="unit" select="string(car:unit)"/>
          <xsl:variable name="carrier" select="self::*[not(@kind='carrier')]/following-sibling::*[1][self::car:extent[@kind='carrier']]/car:display"/>
          <xsl:sequence select="m:df('300','  ',(m:sf('a',(car:quantity,car:display)[1]),m:sf('f',string-join((
            ($m:vocabularies('extent-unit')($unit)?display,$unit[.!=''])[1],$carrier ! ('(' || . || ')')),' '))))"/>
        </xsl:for-each>
        <xsl:for-each select="car:note">
          <xsl:variable name="rule" select="$m:marc/note[current()/@type=tokenize(@type,' ')]"/>
          <xsl:if test="$rule"><xsl:sequence select="m:df($rule/@tag,string(($rule/@ind1,' ')[1]) || ' ',
            m:sf(($rule/@subfield,'a')[1],string-join(($rule/@prefix ! (. || ':'),string-join(car:p ! normalize-space(.),'&#10;&#10;')),' ')))"/></xsl:if>
        </xsl:for-each>
        <xsl:for-each select="car:controlaccess/*">
          <xsl:variable name="type" select="local-name()"/>
          <xsl:variable name="tag" select="(map{'uniform_title':'630','temporal':'648','cultural_context':'651','geographic':'651','genre_form':'655','style_period':'655','occupation':'656','function':'656'}(string(car:part[1]/@type)),
            map{'persname':'600','famname':'600','corpname':'610','geogname':'651','genreform':'655','occupation':'656'}($type),'650')[1]"/>
          <xsl:variable name="ind" select="(map{'lcsh':'0','lcshac':'1','mesh':'2','nal':'3','cash':'5','rvm':'6'}(string(@authority)),if (@authority or $tag='656') then '7' else '4')[1]"/>
          <xsl:sequence select="m:df($tag,(map{'persname':'1','famname':'3','corpname':'2'}($type),if ($tag='630') then '0' else ' ')[1] || $ind,
            (m:marc-heading(.),if ($ind='7') then m:sf('2',@authority) else ()))"/>
        </xsl:for-each>
        <xsl:sequence select="m:df('852','  ',if (exists($local)) then (m:sf('a',$m:marc/@parent-institution),m:sf('b',$local?long))
          else m:sf('a',($agency,$repo)[1]))"/>
        <xsl:if test="normalize-space($fa/@url)"><xsl:sequence select="m:df('856','42',(m:sf('z','Finding aid online:'),m:sf('u',$fa/@url)))"/></xsl:if>
      </xsl:variable>
      <collection><record><leader>00000npc a2200000Ia 4500</leader>
        <controlfield tag="008"><xsl:value-of select="string-join((format-date(current-date(),'[Y01][M01][D01]'), $date-span, ($country,'|||')[1],
          '                 ', if (count($langs) gt 1) then 'mul' else ($langs[matches(.,'^[a-z]{3}$')],'|||')[1],' d'))"/></controlfield>
        <xsl:perform-sort select="$fields"><xsl:sort select="@tag"/></xsl:perform-sort>
        <xsl:variable name="h" select="$m:marc/holdings[$local?short=tokenize(@repositories,' ')]"/>
        <xsl:if test="$h"><xsl:for-each-group select=".//car:container[@kind='top'][not(@type='item_barcode')]" group-by="m:ead-container-barcode(.)">
          <xsl:if test="current-grouping-key()">
            <xsl:variable name="p" select="m:sf('p',current-grouping-key())"/>
            <xsl:sequence select="m:df('863','  ',(m:sf('8','1.' || .),m:sf('a',.),$p)),m:df('949','0 ',(
              $h/@a ! m:sf('a',.),$h/@t ! m:sf('t',.),m:sf('j',$id),$h/@m ! m:sf('m',.),$h/@i ! m:sf('i',.),
              m:sf('s',@location[not(contains(.,'/locations/'))]),
              $p,m:sf('w',upper-case(substring(@type,1,1)) || substring(@type,2) || ' ' || .),m:sf('e',.)))"/>
          </xsl:if>
        </xsl:for-each-group></xsl:if>
      </record></collection>
    </xsl:for-each>
  </xsl:template>
</xsl:stylesheet>
