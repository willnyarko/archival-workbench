<?xml version="1.0" encoding="UTF-8"?>
<!-- Access native CSV fields by code and convert values shared by the
     validator and reader. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:csv="urn:yale:csv:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs csv m">

  <xsl:include href="csv.xsl"/>

  <xsl:function name="m:csv-table" as="element(csv:table)">
    <xsl:param name="driver" as="element(native-importer-csv)"/>
    <xsl:sequence select="m:parse-csv-uri(m:csv-uri($driver))"/>
  </xsl:function>

  <xsl:function name="m:row-fields" as="xs:string*">
    <xsl:param name="row" as="element(csv:record)?"/>
    <xsl:sequence select="$row/csv:field ! string(.)"/>
  </xsl:function>

  <xsl:function name="m:field" as="xs:string">
    <xsl:param name="row" as="xs:string*"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:param name="name" as="xs:string"/>
    <xsl:variable name="pos" select="index-of($headers, $name)[1]" as="xs:integer?"/>
    <xsl:sequence select="if (exists($pos) and exists($row[$pos])) then normalize-space($row[$pos]) else ''"/>
  </xsl:function>

  <xsl:function name="m:boolish-explicit" as="xs:boolean">
    <xsl:param name="value" as="xs:string"/>
    <xsl:sequence select="lower-case(normalize-space($value)) = ('true', 'false', 'yes', 'no', '1', '0')"/>
  </xsl:function>

  <xsl:function name="m:valid-date-token" as="xs:boolean">
    <xsl:param name="value" as="xs:string"/>
    <xsl:variable name="v" select="normalize-space($value)" as="xs:string"/>
    <xsl:sequence select="
      $v = ''
      or (
        matches($v, '^\d{4}(-\d{2}(-\d{2})?)?$')
        and (
          matches($v, '^\d{4}$')
          or matches($v, '^\d{4}-\d{2}$')
          or $v castable as xs:date
        )
        and not(matches($v, '^\d{4}-00'))
        and not(matches($v, '^\d{4}-\d{2}-00$'))
        and not(matches($v, '^\d{4}-(1[3-9]|[2-9][0-9])'))
      )"/>
  </xsl:function>

  <xsl:function name="m:date-floor" as="xs:string">
    <xsl:param name="value" as="xs:string"/>
    <xsl:variable name="v" select="normalize-space($value)" as="xs:string"/>
    <xsl:sequence select="
      if (matches($v, '^\d{4}$')) then concat($v, '-01-01')
      else if (matches($v, '^\d{4}-\d{2}$')) then concat($v, '-01')
      else $v"/>
  </xsl:function>

  <xsl:function name="m:date-ceiling" as="xs:string">
    <xsl:param name="value" as="xs:string"/>
    <xsl:variable name="v" select="normalize-space($value)" as="xs:string"/>
    <xsl:sequence select="
      if (matches($v, '^\d{4}$')) then concat($v, '-12-31')
      else if (matches($v, '^\d{4}-\d{2}$'))
        then string(xs:date(concat($v, '-01')) + xs:yearMonthDuration('P1M') - xs:dayTimeDuration('P1D'))
      else $v"/>
  </xsl:function>

  <xsl:function name="m:container-summary" as="xs:string">
    <xsl:param name="row" as="xs:string*"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:variable name="top" select="string-join((m:field($row, $headers, 'type_1'), m:field($row, $headers, 'indicator_1'))[. != ''], ' ')" as="xs:string"/>
    <xsl:variable name="child" select="string-join((m:field($row, $headers, 'type_2'), m:field($row, $headers, 'indicator_2'))[. != ''], ' ')" as="xs:string"/>
    <xsl:variable name="grandchild" select="string-join((m:field($row, $headers, 'type_3'), m:field($row, $headers, 'indicator_3'))[. != ''], ' ')" as="xs:string"/>
    <xsl:sequence select="string-join(($top, $child, $grandchild)[. != ''], ' / ')"/>
  </xsl:function>

  <xsl:function name="m:date-summary" as="xs:string">
    <xsl:param name="row" as="xs:string*"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:variable name="first" select="
      if (m:field($row, $headers, 'expression') != '') then m:field($row, $headers, 'expression')
      else string-join((m:field($row, $headers, 'begin'), m:field($row, $headers, 'end'))[. != ''], '-')" as="xs:string"/>
    <xsl:variable name="second" select="
      if (m:field($row, $headers, 'expression_2') != '') then m:field($row, $headers, 'expression_2')
      else string-join((m:field($row, $headers, 'begin_2'), m:field($row, $headers, 'end_2'))[. != ''], '-')" as="xs:string"/>
    <xsl:sequence select="string-join(($first, $second)[. != ''], '; ')"/>
  </xsl:function>

  <xsl:function name="m:note-summary" as="xs:string">
    <xsl:param name="row" as="xs:string*"/>
    <xsl:param name="headers" as="xs:string*"/>
    <xsl:sequence select="string-join((
      m:field($row, $headers, 'n_scopecontent'),
      m:field($row, $headers, 'n_accessrestrict'),
      m:field($row, $headers, 'n_userestrict'),
      m:field($row, $headers, 'n_physdesc')
    )[. != ''], ' ')"/>
  </xsl:function>
</xsl:stylesheet>
