<?xml version="1.0" encoding="UTF-8"?>
<!-- Project a described collection into MARC21slim. Organization notes supply 351$a; access points supply 6xx/7xx fields.
     A component count is not a hierarchical level and must not be written in 351$c. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs car m">

  <xsl:function name="m:marc-access-tag" as="xs:string">
    <xsl:param name="point" as="element()"/>
    <xsl:choose>
      <xsl:when test="local-name($point) = ('persname', 'famname')">600</xsl:when>
      <xsl:when test="local-name($point) = 'corpname'">610</xsl:when>
      <xsl:when test="local-name($point) = 'subject'">650</xsl:when>
      <xsl:when test="local-name($point) = 'geogname'">651</xsl:when>
      <xsl:when test="local-name($point) = 'genreform'">655</xsl:when>
      <xsl:when test="local-name($point) = 'occupation'">656</xsl:when>
      <xsl:otherwise>650</xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <xsl:function name="m:marc-access-ind1" as="xs:string">
    <xsl:param name="point" as="element()"/>
    <xsl:choose>
      <xsl:when test="local-name($point) = 'persname'">1</xsl:when>
      <xsl:when test="local-name($point) = 'famname'">3</xsl:when>
      <xsl:when test="local-name($point) = 'corpname'">2</xsl:when>
      <xsl:otherwise><xsl:sequence select="' '"/></xsl:otherwise>
    </xsl:choose>
  </xsl:function>

  <xsl:function name="m:marc-access-ind2" as="xs:string">
    <xsl:param name="point" as="element()"/>
    <xsl:variable name="authority" select="lower-case(normalize-space(string($point/@authority)))"/>
    <xsl:sequence select="if ($authority = 'lcsh') then '0' else if ($authority != '') then '7' else ' '"/>
  </xsl:function>

  <xsl:template name="m:canonical-to-marc21">
    <xsl:param name="record" as="element(car:record)"/>
    <!-- The native spreadsheet supplies a synthetic collection date. Only EAD supplies descriptive dates. -->
    <xsl:variable name="source" select="$record/car:provenance/car:source"/>
    <xsl:variable name="resource" select="$record/car:resource"/>
    <xsl:variable name="ead" select="$record/car:resource[m:is-ead-kind($source/@kind)]"/>
    <xsl:variable name="dates" select="$ead/car:date[car:display[normalize-space()] or @normal[normalize-space()]]"/>
    <xsl:variable name="languages" select="distinct-values($ead/car:language/@code ! lower-case(normalize-space(.)))[matches(., '^[a-z]{3}$')]"/>
    <xsl:variable name="holder" select="$ead/car:repository[@source='repository']"/>
    <xsl:variable name="agency" select="($source/@agency-code, 'CtY')[1]"/>
    <xsl:variable name="range-pattern" select="'^[0-9]{4}(-[0-9]{2}){0,2}/[0-9]{4}(-[0-9]{2}){0,2}$'"/>
    <xsl:variable name="ranges" select="$dates[matches(@normal, $range-pattern)]"/>
    <xsl:variable name="range" select="($ranges[@type='inclusive'], $ranges[@type='bulk'])[1]"/>
    <collection xmlns="http://www.loc.gov/MARC21/slim">
      <record>
        <leader>00000npc a2200000Ia 4500</leader>
        <controlfield tag="008"><xsl:value-of select="
          format-date(current-date(), '[Y01,2-2][M01][D01]') ||
          (if ($range) then (if ($range/@type='bulk') then 'k' else 'i') ||
            substring($range/@normal, 1, 4) || substring(substring-after($range/@normal, '/'), 1, 4)
           else '|||||||||') ||
          (if (upper-case($holder/@country) = 'US') then 'xxu' else '|||') ||
          string-join((1 to 17) ! '|') || ($languages[1], '|||')[1] || '||'"/></controlfield>
        <xsl:for-each select="$resource/car:identifier[@kind='ead-id'][normalize-space()]">
          <datafield tag="035" ind1=" " ind2=" "><subfield code="9"><xsl:value-of select="."/></subfield></datafield>
        </xsl:for-each>
        <datafield tag="040" ind1=" " ind2=" ">
          <subfield code="a"><xsl:value-of select="$agency"/></subfield>
          <subfield code="b"><xsl:value-of select="($source/@description-language, 'eng')[1]"/></subfield>
          <subfield code="e">dacs</subfield>
          <subfield code="c"><xsl:value-of select="$agency"/></subfield>
        </datafield>
        <xsl:if test="exists($languages)">
          <datafield tag="041" ind1=" " ind2=" ">
            <xsl:for-each select="$languages"><subfield code="a"><xsl:value-of select="."/></subfield></xsl:for-each>
          </datafield>
        </xsl:if>
        <xsl:for-each select="$resource/car:identifier[@kind='call-number'][normalize-space()][1]">
          <datafield tag="099" ind1=" " ind2=" "><subfield code="a"><xsl:value-of select="."/></subfield></datafield>
        </xsl:for-each>
        <xsl:variable name="creators" select="$record/car:resource/car:origination[@kind = 'creator']"/>
        <xsl:for-each select="$creators[1]">
          <datafield tag="{if (@name-type = 'corporate') then '110' else '100'}" ind1="{if (@name-type = 'family') then '3' else if (@name-type = 'corporate') then '2' else '1'}" ind2=" ">
            <subfield code="a"><xsl:value-of select="."/></subfield>
            <xsl:if test="@role != ''">
              <subfield code="e"><xsl:value-of select="@role"/></subfield>
            </xsl:if>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$resource/car:title[@kind='primary'][normalize-space()][1]">
          <datafield tag="245" ind1="0" ind2="0">
            <subfield code="a"><xsl:value-of select="."/></subfield>
            <xsl:for-each-group select="$dates" group-by="if (@type='bulk') then 'g' else 'f'">
              <xsl:sort select="current-grouping-key()"/>
              <subfield code="{current-grouping-key()}"><xsl:value-of
                select="current-group() ! normalize-space((car:display[normalize-space()], @normal)[1])" separator="; "/></subfield>
            </xsl:for-each-group>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$ead/car:extent/car:display[normalize-space()]">
          <datafield tag="300" ind1=" " ind2=" "><subfield code="a"><xsl:value-of select="."/></subfield></datafield>
        </xsl:for-each>
        <xsl:variable name="organization" select="$record/car:resource/car:note[@type = 'arrangement']/car:p[1][normalize-space(.)]"/>
        <xsl:if test="exists($organization)">
          <datafield tag="351" ind1=" " ind2=" ">
            <xsl:for-each select="$organization">
              <subfield code="a"><xsl:value-of select="."/></subfield>
            </xsl:for-each>
          </datafield>
        </xsl:if>
        <xsl:for-each select="$record/car:resource/car:note[@type = 'abstract']">
          <datafield tag="520" ind1="3" ind2=" ">
            <subfield code="a"><xsl:value-of select="car:p[1]"/></subfield>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$record/car:resource/car:note[@type = 'scopecontent']">
          <datafield tag="520" ind1="2" ind2=" ">
            <subfield code="a"><xsl:value-of select="car:p[1]"/></subfield>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$record/car:resource/car:note[@type = 'bioghist']">
          <datafield tag="545" ind1=" " ind2=" ">
            <subfield code="a"><xsl:value-of select="car:p[1]"/></subfield>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$ead/car:note[@type='langmaterial'][car:p[normalize-space()]]">
          <datafield tag="546" ind1=" " ind2=" ">
            <subfield code="a"><xsl:value-of select="car:p" separator="&#10;&#10;"/></subfield>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$record/car:resource/car:note[@type = 'accessrestrict']">
          <datafield tag="506" ind1=" " ind2=" ">
            <subfield code="a"><xsl:value-of select="car:p[1]"/></subfield>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$record/car:resource/car:note[@type = 'userestrict']">
          <datafield tag="540" ind1=" " ind2=" ">
            <subfield code="a"><xsl:value-of select="car:p[1]"/></subfield>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$record/car:resource/car:note[@type = 'acqinfo']">
          <datafield tag="541" ind1=" " ind2=" ">
            <subfield code="a"><xsl:value-of select="car:p[1]"/></subfield>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$record/car:resource/car:note[@type = 'processinfo']">
          <datafield tag="583" ind1=" " ind2=" ">
            <subfield code="a"><xsl:value-of select="car:p[1]"/></subfield>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$record/car:resource/car:note[@type = 'prefercite']">
          <datafield tag="524" ind1=" " ind2=" ">
            <subfield code="a"><xsl:value-of select="car:p[1]"/></subfield>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$record/car:resource/car:controlaccess/*">
          <datafield tag="{m:marc-access-tag(.)}" ind1="{m:marc-access-ind1(.)}" ind2="{m:marc-access-ind2(.)}">
            <subfield code="a"><xsl:value-of select="."/></subfield>
            <xsl:if test="@authfilenumber != ''">
              <subfield code="0"><xsl:value-of select="@authfilenumber"/></subfield>
            </xsl:if>
            <xsl:if test="@authority != ''">
              <subfield code="2"><xsl:value-of select="@authority"/></subfield>
            </xsl:if>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$creators[position() != 1]">
          <datafield tag="{if (@name-type = 'corporate') then '710' else '700'}" ind1="{if (@name-type = 'family') then '3' else if (@name-type = 'corporate') then '2' else '1'}" ind2=" ">
            <subfield code="a"><xsl:value-of select="."/></subfield>
          </datafield>
        </xsl:for-each>
        <xsl:for-each select="$holder">
          <datafield tag="852" ind1=" " ind2=" "><subfield code="a"><xsl:value-of select="."/></subfield></datafield>
        </xsl:for-each>
      </record>
    </collection>
  </xsl:template>
</xsl:stylesheet>
