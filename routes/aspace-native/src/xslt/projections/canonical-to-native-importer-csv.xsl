<?xml version="1.0" encoding="UTF-8"?>
<!-- Write a canonical record as native CSV. The contract file defines the two header
     rows, the field codes and the labels. -->
<xsl:stylesheet version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:csv="urn:yale:csv:1"
  xmlns:car="urn:yale:canonical-archival-record:1"
  xmlns:m="urn:yale:bulk-import-workflow:local"
  exclude-result-prefixes="xs csv car m">

  <xsl:include href="../lib/csv.xsl"/>
  <xsl:include href="../lib/native-vocabularies.xsl"/>

  <xsl:output method="text" encoding="UTF-8"/>
  <xsl:strip-space elements="*"/>

  <xsl:param name="target-resource-uri" as="xs:string" select="''"/>

  <xsl:variable name="m:supplied-resource-uri" as="xs:string" select="normalize-space($target-resource-uri)"/>
  <xsl:param name="ead-id" as="xs:string" select="''"/>
  <xsl:param name="publish" as="xs:string" select="'false'"/>
  <!-- Emit the numeric note flag with the same visibility the 3.3.1 loader would give the supplied value. -->
  <xsl:variable name="m:note-publish" as="xs:string"
    select="if (normalize-space($publish) = ('', '1')) then normalize-space($publish) else '0'"/>

  <xsl:variable name="m:native-template" as="element(csv:table)"
    select="m:parse-csv-uri(resolve-uri('../../contracts/native-importer-columns.csv', static-base-uri()))"/>
  <xsl:variable name="m:native-field-codes" as="xs:string*"
    select="$m:native-template/csv:record[1]/csv:field ! string(.)"/>
  <xsl:variable name="m:native-field-names" as="xs:string*"
    select="$m:native-template/csv:record[2]/csv:field ! string(.)"/>

  <xsl:function name="m:native-clean" as="xs:string">
    <xsl:param name="value" as="item()*"/>
    <xsl:sequence select="replace(normalize-space(string-join($value ! string(.), ' ')), '[&#9;&#10;&#13;]+', ' ')"/>
  </xsl:function>

  <xsl:function name="m:native-escape-title-text" as="xs:string">
    <xsl:param name="value" as="xs:string"/>
    <xsl:sequence select="replace(replace(replace($value, '&amp;', '&amp;amp;'), '&lt;', '&amp;lt;'), '&gt;', '&amp;gt;')"/>
  </xsl:function>

  <xsl:function name="m:native-csv-title" as="xs:string">
    <xsl:param name="title" as="element()?"/>
    <xsl:sequence select="if ($title/car:inline[@type = 'title'])
      then m:native-clean(string-join($title/node() !
        (if (self::car:inline[@type = 'title'])
        then '&lt;title&gt;' || m:native-escape-title-text(string(.)) || '&lt;/title&gt;'
        else m:native-escape-title-text(string(.))), ''))
      else m:native-clean($title)"/>
  </xsl:function>

  <xsl:function name="m:native-title-case" as="xs:string">
    <xsl:param name="value" as="xs:string"/>
    <xsl:sequence select="m:native-container-label(normalize-space($value))"/>
  </xsl:function>

  <xsl:function name="m:native-normal-start" as="xs:string">
    <xsl:param name="normal" as="xs:string"/>
    <xsl:sequence select="(tokenize($normal, '/')[1], '')[1]"/>
  </xsl:function>

  <xsl:function name="m:native-normal-end" as="xs:string">
    <xsl:param name="normal" as="xs:string"/>
    <xsl:variable name="parts" select="tokenize($normal, '/')"/>
    <xsl:sequence select="if (count($parts) gt 1) then $parts[2] else ''"/>
  </xsl:function>

  <xsl:function name="m:native-note" as="xs:string">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:param name="type" as="xs:string"/>
    <xsl:variable name="notes" select="$component/car:note[@type = $type]"/>
    <xsl:sequence select="if ($type = 'accessrestrict')
      then string-join(($notes ! m:native-clean(car:p))[. != ''], '&#10;&#10;')
      else m:native-clean($notes[1]/car:p)"/>
  </xsl:function>


  <!-- Access points of a component become agent and subject columns. The index in the column name
       selects the n-th access point of that kind, in document order. -->
  <xsl:function name="m:native-agent-field" as="xs:string">
    <xsl:param name="nodes" as="element()*"/>
    <xsl:param name="code" as="xs:string"/>
    <xsl:variable name="n" select="xs:integer(replace($code, '^.*_([0-9]+)$', '$1'))" as="xs:integer"/>
    <xsl:variable name="node" select="$nodes[$n]" as="element()?"/>
    <xsl:sequence select="
      if (empty($node)) then ''
      else if (matches($code, '_header_[0-9]+$')) then m:native-clean($node)
      else if (matches($code, '_role_[0-9]+$')) then 'subject'
      else ''"/>
  </xsl:function>

  <xsl:function name="m:native-subject-type" as="xs:string">
    <xsl:param name="node" as="element()"/>
    <xsl:sequence select="
      if (local-name($node) = 'geogname') then 'geographic'
      else if (local-name($node) = 'genreform') then 'genre_form'
      else if (local-name($node) = 'occupation') then 'occupation'
      else 'topical'"/>
  </xsl:function>

  <xsl:function name="m:native-subject-field" as="xs:string">
    <xsl:param name="nodes" as="element()*"/>
    <xsl:param name="code" as="xs:string"/>
    <xsl:variable name="n" select="xs:integer(replace($code, '^subject_([0-9]+)_.*$', '$1'))" as="xs:integer"/>
    <xsl:variable name="node" select="$nodes[$n]" as="element()?"/>
    <xsl:sequence select="
      if (empty($node)) then ''
      else if (ends-with($code, '_term')) then m:native-clean($node)
      else if (ends-with($code, '_type')) then m:native-subject-type($node)
      else if (ends-with($code, '_source')) then m:native-clean($node/@authority)
      else ''"/>
  </xsl:function>

  <xsl:function name="m:native-container" as="element(car:container)?">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:param name="kind" as="xs:string"/>
    <xsl:sequence select="$component/car:container[@kind = $kind][1]"/>
  </xsl:function>

  <!-- Container types each template level accepts. -->
  <xsl:function name="m:native-type-allowed" as="xs:boolean">
    <xsl:param name="type" as="xs:string"/>
    <xsl:param name="level" as="xs:integer"/>
    <xsl:sequence select="m:native-title-case($type) = 'Oversize' or m:native-vocabulary-accepts('container_type', m:native-title-case($type))"/>
  </xsl:function>

  <!-- One level (1 top, 2 child, 3 grandchild) of a container instance. An instance begins at a top
       container. A level is written only when its type and every level above it are template types. -->
  <xsl:function name="m:native-instance-part" as="element(car:container)?">
    <xsl:param name="component" as="element(car:component)"/>
    <xsl:param name="instance" as="xs:integer"/>
    <xsl:param name="level" as="xs:integer"/>
    <xsl:variable name="top" select="$component/car:container[@kind = 'top'][$instance]" as="element(car:container)?"/>
    <xsl:variable name="child" select="($component/car:container[@kind = 'child'][preceding-sibling::car:container[@kind = 'top'][1] is $top])[1]" as="element(car:container)?"/>
    <xsl:variable name="third" select="($component/car:container[@kind = 'third'][preceding-sibling::car:container[@kind = 'top'][1] is $top])[1]" as="element(car:container)?"/>
    <xsl:variable name="ok1" select="exists($top) and m:native-type-allowed(string($top/@type), 1)" as="xs:boolean"/>
    <xsl:variable name="ok2" select="$ok1 and exists($child) and m:native-type-allowed(string($child/@type), 2)" as="xs:boolean"/>
    <xsl:variable name="ok3" select="$ok2 and exists($third) and m:native-type-allowed(string($third/@type), 3)" as="xs:boolean"/>
    <xsl:sequence select="if ($level = 1 and $ok1) then $top else if ($level = 2 and $ok2) then $child else if ($level = 3 and $ok3) then $third else ()"/>
  </xsl:function>

  <xsl:template match="/car:record">
    <xsl:call-template name="m:canonical-to-native-importer-csv">
      <xsl:with-param name="record" select="."/>
    </xsl:call-template>
  </xsl:template>

  <xsl:template name="m:canonical-to-native-importer-csv">
    <xsl:param name="record" as="element(car:record)"/>
    <xsl:if test="$m:supplied-resource-uri != '' and
      not(matches($m:supplied-resource-uri, '^/repositories/[0-9]+/resources/[0-9]+$'))">
      <xsl:message terminate="yes">The Resource URI must look like /repositories/2/resources/123. Correct the prompt and run Generate spreadsheet from EAD again.</xsl:message>
    </xsl:if>
    <xsl:value-of select="string-join($m:native-field-codes ! m:csv-escape(.), ',')"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:value-of select="string-join($m:native-field-names ! m:csv-escape(.), ',')"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:variable name="resolved-call-number" select="(if (exists($record/car:resource/car:identifier[@kind = ('call-number', 'ead-id')])) then $record/car:resource/car:identifier[@kind = 'call-number'][1]/string() else ($record/car:resource/car:identifier[@primary = 'true'][1]/string(), $record/car:resource/car:identifier[@kind = 'local'][1]/string()), '')[1]" as="xs:string"/>
    <xsl:variable name="resolved-ead" select="($ead-id[. != ''], $record/car:resource/car:identifier[@kind = 'ead-id'][1]/string(), '')[1]" as="xs:string"/>
    <xsl:variable name="resolved-uri" select="($m:supplied-resource-uri[. != ''], $record/car:resource/car:identifier[@kind = 'aspace-resource-uri'][1]/string(), '')[1]" as="xs:string"/>
    <xsl:apply-templates select="$record/car:resource/car:component" mode="m:native-csv-row">
      <xsl:with-param name="call-number" select="$resolved-call-number" tunnel="yes"/>
      <xsl:with-param name="ead" select="$resolved-ead" tunnel="yes"/>
      <xsl:with-param name="res-uri" select="$resolved-uri" tunnel="yes"/>
    </xsl:apply-templates>
  </xsl:template>

  <xsl:template match="car:component" mode="m:native-csv-row">
    <xsl:param name="call-number" as="xs:string" tunnel="yes"/>
    <xsl:param name="ead" as="xs:string" tunnel="yes"/>
    <xsl:param name="res-uri" as="xs:string" tunnel="yes"/>
    <xsl:variable name="component" select="." as="element(car:component)"/>
    <!-- Keep the inclusive/other pairing when present. The loader stops at the first empty date group. -->
    <xsl:variable name="dates" select="car:date[normalize-space(car:display) or normalize-space(@normal)]"/>
    <xsl:variable name="date" select="($dates[@type = 'inclusive'], $dates)[1]"/>
    <xsl:variable name="remaining-dates" select="$dates except $date"/>
    <xsl:variable name="date2" select="($remaining-dates[@type != 'inclusive'], $remaining-dates)[1]"/>
    <xsl:variable name="normal" select="m:native-clean($date/@normal)" as="xs:string"/>
    <xsl:variable name="normal2" select="m:native-clean($date2/@normal)" as="xs:string"/>
    <xsl:variable name="measured" select="$component/car:extent[car:quantity]" as="element(car:extent)*"/>
    <xsl:variable name="extent" select="$measured[1]" as="element(car:extent)?"/>
    <xsl:variable name="extent2" select="$measured[2]" as="element(car:extent)?"/>
    <xsl:variable name="agents-people" select="$component/car:controlaccess/car:persname" as="element()*"/>
    <xsl:variable name="agents-families" select="$component/car:controlaccess/car:famname" as="element()*"/>
    <xsl:variable name="agents-corporate" select="$component/car:controlaccess/car:corpname" as="element()*"/>
    <xsl:variable name="subjects" select="$component/car:controlaccess/(car:subject | car:geogname | car:genreform | car:occupation)" as="element()*"/>
    <xsl:variable name="dao" select="$component/car:digitalobject[1]" as="element(car:digitalobject)?"/>
    <xsl:variable name="languages" select="$component/car:language" as="element(car:language)*"/>
    <xsl:variable name="top" select="m:native-instance-part($component, 1, 1)" as="element(car:container)?"/>
    <xsl:variable name="child" select="m:native-instance-part($component, 1, 2)" as="element(car:container)?"/>
    <xsl:variable name="third" select="m:native-instance-part($component, 1, 3)" as="element(car:container)?"/>
    <xsl:variable name="top2" select="m:native-instance-part($component, 2, 1)" as="element(car:container)?"/>
    <xsl:variable name="child2" select="m:native-instance-part($component, 2, 2)" as="element(car:container)?"/>
    <xsl:variable name="third2" select="m:native-instance-part($component, 2, 3)" as="element(car:container)?"/>
    <!-- Access notes contain the source conditions. EAD does not supply the component checkbox for restrictions_flag. -->
    <xsl:variable name="row-values" as="xs:string*">
      <xsl:for-each select="$m:native-field-codes">
        <xsl:variable name="code" select="." as="xs:string"/>
        <xsl:sequence select="
          if ($code = 'collection_id') then $call-number
          else if ($code = 'ead') then $ead
          else if ($code = 'res_uri') then $res-uri
          else if ($code = 'ref_id') then m:native-clean($component/car:identifier[@kind = ('component-id', 'ref_id')][1])
          else if ($code = 'title') then m:native-csv-title(($component/car:title[@kind = 'primary'], $component/car:title)[1])
          else if ($code = 'unit_id') then m:native-clean($component/car:identifier[@kind = 'unitid'][1])
          else if ($code = 'hierarchy') then string(count($component/ancestor::car:component) + 1)
          else if ($code = 'level') then (if ($component/@otherlevel) then 'otherlevel' else string($component/@level))
          else if ($code = 'other_level') then string($component/@otherlevel)
          else if ($code = 'publish') then $publish
          else if ($code = 'dates_label') then (if ($date) then string(($date/@label, 'creation')[1]) else '')
          else if ($code = 'begin') then m:native-normal-start($normal)
          else if ($code = 'end') then m:native-normal-end($normal)
          else if ($code = 'date_type') then (if ($date) then string($date/@type) else '')
          else if ($code = 'expression') then m:native-clean($date/car:display)
          else if ($code = 'dates_label_2') then (if ($date2) then string(($date2/@label, 'creation')[1]) else '')
          else if ($code = 'begin_2') then m:native-normal-start($normal2)
          else if ($code = 'end_2') then m:native-normal-end($normal2)
          else if ($code = 'date_type_2') then (if ($date2) then string($date2/@type) else '')
          else if ($code = 'expression_2') then m:native-clean($date2/car:display)
          else if ($code = 'portion') then (if ($extent) then string(($extent/@portion, 'whole')[1]) else '')
          else if ($code = 'number') then m:native-clean($extent/car:quantity)
          else if ($code = 'extent_type') then m:native-clean($extent/car:unit)
          else if ($code = 'container_summary') then m:native-clean($extent/car:summary)
          else if ($code = 'physical_details') then m:native-clean($extent/car:physical-details)
          else if ($code = 'dimensions') then m:native-clean($extent/car:dimensions)
          else if ($code = 'portion_2') then (if ($extent2) then string(($extent2/@portion, 'whole')[1]) else '')
          else if ($code = 'number_2') then m:native-clean($extent2/car:quantity)
          else if ($code = 'extent_type_2') then m:native-clean($extent2/car:unit)
          else if ($code = 'container_summary_2') then m:native-clean($extent2/car:summary)
          else if ($code = 'physical_details_2') then m:native-clean($extent2/car:physical-details)
          else if ($code = 'dimensions_2') then m:native-clean($extent2/car:dimensions)
          else if ($code = 'date_certainty') then string($date/@certainty)
          else if ($code = 'date_certainty_2') then string($date2/@certainty)
          else if ($code = 'l_lang') then string($languages[1]/@code)
          else if ($code = 'l_langscript') then string($languages[1]/@script)
          else if ($code = 'l_lang_2') then string($languages[2]/@code)
          else if ($code = 'l_langscript_2') then string($languages[2]/@script)
          else if ($code = 'n_langmaterial') then m:native-note($component, 'langmaterial')
          else if ($code = 'p_langmaterial') then (if (m:native-note($component, 'langmaterial') != '') then $m:note-publish else '')
          else if ($code = 'digital_object_id') then string($dao/@identifier)
          else if ($code = 'digital_object_title') then string($dao/@title)
          else if ($code = 'digital_object_publish') then (if ($dao) then $publish else '')
          else if ($code = 'digital_object_link') then string($dao/@href)
          else if ($code = 'digital_object_link_publish') then (if ($dao/@href) then $publish else '')
          else if ($code = 'thumbnail') then string($dao/@thumbnail)
          else if ($code = 'thumbnail_publish') then (if ($dao/@thumbnail) then $publish else '')
          else if (matches($code, '^people_agent_(header|role)_[0-9]+$')) then m:native-agent-field($agents-people, $code)
          else if (matches($code, '^families_agent_(header|role)_[0-9]+$')) then m:native-agent-field($agents-families, $code)
          else if (matches($code, '^corporate_entities_agent_(header|role)_[0-9]+$')) then m:native-agent-field($agents-corporate, $code)
          else if (matches($code, '^subject_[0-9]+_(term|type|source)$')) then m:native-subject-field($subjects, $code)
          else if ($code = 'cont_instance_type') then (if ($top) then (string($top/@label)[. != ''], 'Mixed Materials')[1] else '')
          else if ($code = 'cont_instance_type_2') then (if ($top2) then (string($top2/@label)[. != ''], 'Mixed Materials')[1] else '')
          else if ($code = 'type_1_2') then m:native-title-case(string($top2/@type))
          else if ($code = 'indicator_1_2') then m:native-clean($top2)
          else if ($code = 'barcode_2') then m:native-clean($top2/@barcode)
          else if ($code = 'type_2_2') then m:native-title-case(string($child2/@type))
          else if ($code = 'indicator_2_2') then m:native-clean($child2)
          else if ($code = 'type_3_2') then m:native-title-case(string($third2/@type))
          else if ($code = 'indicator_3_2') then m:native-clean($third2)
          else if ($code = 'type_1') then m:native-title-case(string($top/@type))
          else if ($code = 'indicator_1') then m:native-clean($top)
          else if ($code = 'barcode') then m:native-clean($top/@barcode)
          else if ($code = 'type_2') then m:native-title-case(string($child/@type))
          else if ($code = 'indicator_2') then m:native-clean($child)
          else if ($code = 'type_3') then m:native-title-case(string($third/@type))
          else if ($code = 'indicator_3') then m:native-clean($third)
          else if ($code = 'n_scopecontent') then m:native-note($component, 'scopecontent')
          else if ($code = 'p_scopecontent') then (if (m:native-note($component, 'scopecontent') != '') then $m:note-publish else '')
          else if ($code = 'n_accessrestrict') then m:native-note($component, 'accessrestrict')
          else if ($code = 'p_accessrestrict') then (if (m:native-note($component, 'accessrestrict') != '') then $m:note-publish else '')
          else if ($code = 'n_userestrict') then m:native-note($component, 'userestrict')
          else if ($code = 'p_userestrict') then (if (m:native-note($component, 'userestrict') != '') then $m:note-publish else '')
          else if ($code = 'n_bioghist') then m:native-note($component, 'bioghist')
          else if ($code = 'p_bioghist') then (if (m:native-note($component, 'bioghist') != '') then $m:note-publish else '')
          else if ($code = 'n_arrangement') then m:native-note($component, 'arrangement')
          else if ($code = 'p_arrangement') then (if (m:native-note($component, 'arrangement') != '') then $m:note-publish else '')
          else if ($code = 'n_acqinfo') then m:native-note($component, 'acqinfo')
          else if ($code = 'p_acqinfo') then (if (m:native-note($component, 'acqinfo') != '') then $m:note-publish else '')
          else if ($code = 'n_prefercite') then m:native-note($component, 'prefercite')
          else if ($code = 'p_prefercite') then (if (m:native-note($component, 'prefercite') != '') then $m:note-publish else '')
          else if ($code = 'n_processinfo') then m:native-note($component, 'processinfo')
          else if ($code = 'p_processinfo') then (if (m:native-note($component, 'processinfo') != '') then $m:note-publish else '')
          else if ($code = 'n_odd') then m:native-note($component, 'odd')
          else if ($code = 'p_odd') then (if (m:native-note($component, 'odd') != '') then $m:note-publish else '')
          else if ($code = 'n_physdesc') then m:native-note($component, 'phystech')
          else if ($code = 'p_physdesc') then (if (m:native-note($component, 'phystech') != '') then $m:note-publish else '')
          else if ($code = 'n_abstract') then m:native-note($component, 'abstract')
          else if ($code = 'p_abstract') then (if (m:native-note($component, 'abstract') != '') then $m:note-publish else '')
          else if ($code = 'n_custodhist') then m:native-note($component, 'custodhist')
          else if ($code = 'p_custodhist') then (if (m:native-note($component, 'custodhist') != '') then $m:note-publish else '')
          else if ($code = 'n_dimensions') then m:native-note($component, 'dimensions')
          else if ($code = 'p_dimensions') then (if (m:native-note($component, 'dimensions') != '') then $m:note-publish else '')
          else if ($code = 'n_physfacet') then m:native-note($component, 'physfacet')
          else if ($code = 'p_physfacet') then (if (m:native-note($component, 'physfacet') != '') then $m:note-publish else '')
          else if ($code = 'n_relatedmaterial') then m:native-note($component, 'relatedmaterial')
          else if ($code = 'p_relatedmaterial') then (if (m:native-note($component, 'relatedmaterial') != '') then $m:note-publish else '')
          else if ($code = 'n_separatedmaterial') then m:native-note($component, 'separatedmaterial')
          else if ($code = 'p_separatedmaterial') then (if (m:native-note($component, 'separatedmaterial') != '') then $m:note-publish else '')
          else if ($code = 'n_physloc') then m:native-note($component, 'physloc')
          else if ($code = 'p_physloc') then (if (m:native-note($component, 'physloc') != '') then $m:note-publish else '')
          else ''"/>
      </xsl:for-each>
    </xsl:variable>
    <xsl:value-of select="string-join($row-values ! m:csv-escape(.), ',')"/>
    <xsl:text>&#10;</xsl:text>
    <xsl:apply-templates select="car:component" mode="m:native-csv-row"/>
  </xsl:template>
</xsl:stylesheet>
