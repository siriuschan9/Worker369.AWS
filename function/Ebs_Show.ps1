function Show-Ebs
{
    [CmdletBinding(DefaultParameterSetName = 'PredefinedView')]
    [Alias('ebs_show')]
    param (
        [Parameter(ParameterSetName = 'PredefinedView', Position = 0)]
        [ValidateSet(
            'Attachments', 'Attributes', 'Encryption', 'Default', 'MultiAz'
        )]
        [string]
        $View = 'Default',

        [Parameter(ParameterSetName = 'CustomView')]
        [ValidateSet(
            'Attachments', 'AttachTime', 'AvailabilityZone', 'AvailabilityZones', 'CreateTime', 'DeleteOnTermination',
            'Device', 'Encrypted', 'Instance', 'Iops', 'KmsKey', 'KmsKeyAlias', 'KmsKeyId', 'MultiAttach', 'MultiAz',
            'Name', 'PrimaryAz', 'Size', 'SnapshotId', 'StandbyAz', 'State', 'Throughput', 'TrimOnAttach', 'TrimState',
            'VolumeId', 'VolumeType'
        )]
        [string[]]
        $CustomView,

        [Amazon.EC2.Model.Filter[]]
        $Filter,

        [ValidateSet(
            'AvailabilityZone', 'Encrypted', 'SnapshotId', 'State', $null)]
        [string]
        $GroupBy = 'State',

        [Int[]]
        $Sort,

        [Int[]]
        $Exclude,

        [scriptblock]
        $Where = {$true},

        [switch]
        $PassThru,

        [switch]
        $PlainText,

        [switch]
        $NoRowSeparator
    )

    # Use snake_case.
    $_view             = $View
    $_custom_view      = $CustomView
    $_filter           = $Filter
    $_group_by         = $GroupBy
    $_sort             = $Sort
    $_exclude          = $Exclude
    $_where            = $Where
    $_pass_thru        = $PassThru.IsPresent
    $_plain_text       = $PlainText.IsPresent
    $_no_row_separator = $NoRowSeparator.IsPresent

    # For easy pick-up later.
    $_cmdlet_name = $PSCmdlet.MyInvocation.MyCommand.Name
    $_dash        = $_plain_text ? '-' : "$($PSStyle.Dim)-$($PSStyle.Reset)"
    $_branch      = $_plain_text ? '|-' : "$($PSStyle.Dim)|-$($PSStyle.Reset)"

    # Gibibyte multiplier
    $_gib = 1024 * 1024 * 1024

    # Hashtable for Select-Object.
    $_select_definition = @{
        Attachments = {
            ($_.Attachments | Sort-Object InstanceId, EbsCardIndex, Device | ForEach-Object {
                $_instance = `
                    $_ec2_lookup[$_.InstanceId] |
                    Get-ResourceString -IdPropertyName 'InstanceId' -TagPropertyName 'Tags' -PlainText:$_plain_text
                $_device = $_.Device
                $_instance
                " $($_branch) $($_device)"
            }) ?? $_dash
        }
        AttachTime = {
            (
                $_.Attachments |
                Sort-Object InstanceId, EbsCardIndex, Device |
                Select-Object -ExpandProperty AttachTime
            ) ?? $_dash
        }
        AvailabilityZone = {
            $_.AvailabilityZone
        }
        AvailabilityZones= {
            $_primary = $_.AvailabilityZone
            $_standby = ($_.MultiAvailabilityZoneConfiguration `
                | Select-Object -ExpandProperty StandbyAvailabilityZones `
                | Select-Object -ExpandProperty AvailabilityZone `
                | Sort-Object
            ) ?? $_dash
            "Primary: $($_primary)"
            "Standby: $($_standby)"
        }
        CreateTime = {
            $_.CreateTime
        }
        DeleteOnTermination = {
            ($_.Attachments | Sort-Object InstanceId, EbsCardIndex, Device | ForEach-Object {
                $_desc = $_.DeleteOnTermination ? 'enabled' : 'disabled'
                New-Checkbox -PlainText:$_plain_text -Description $_desc $_.DeleteOnTermination
            }) ?? $_dash
        }
        Device = {
            (
                $_.Attachments |
                Sort-Object InstanceId, EbsCardIndex, Device |
                Select-Object -ExpandProperty Device
            ) ?? $_dash
        }
        Encrypted = {
            New-Checkbox -PlainText:$_plain_text $_.Encrypted
        }
        Instance = {
            ($_.Attachments | Sort-Object InstanceId, EbsCardIndex, Device | ForEach-Object {
                $_ec2_lookup[$_.InstanceId] |
                Get-ResourceString -IdPropertyName 'InstanceId' -TagPropertyName 'Tags' -PlainText:$_plain_text
            }) ?? $_dash
        }
        Iops = {
            New-NumberInfo $_.Iops
        }
        KmsKey = {
            if ($_.KmsKeyId) {
                $_key_id = ($_.KmsKeyId -split '/')[-1]
                $_alias  = $_alias_lookup[$_key_id] -as [string[]]
                $_alias -and $_alias.Count -eq 1 ? $_alias[0] : $_key_id
            } else {
                $_dash
            }
        }
        KmsKeyAlias = {
            if ($_.KmsKeyId) {
                $_key_id = ($_.KmsKeyId -split '/')[-1]
                $_alias_lookup[$_key_id] ?? $_Dash
            } else {
                $_dash
            }
        }
        KmsKeyId = {
            $_.KmsKeyId ? ($_.KmsKeyId -split '/')[-1] : $_dash
        }
        MultiAttach = {
            New-Checkbox -PlainText:$_plain_text $_.MultiAttachEnabled
        }
        MultiAz = {
            New-Checkbox -PlainText:$_plain_text ($_.MultiAvailabilityZoneConfiguration -as [bool])
        }
        Name = {
            $_.Tags | Where-Object Key -eq 'Name' | Select-Object -ExpandProperty Value
        }
        PrimaryAz = {
            $_.AvailabilityZone
        }
        Size = {
            New-ByteInfo ($_.Size * $_gib)
        }
        SnapshotId = {
            [string]::IsNullOrEmpty($_.SnapshotId) ? $_dash : $_.SnapshotId
        }
        StandbyAz = {
            ($_.MultiAvailabilityZoneConfiguration `
                | Select-Object -ExpandProperty StandbyAvailabilityZones `
                | Select-Object -ExpandProperty AvailabilityZone `
                | Sort-Object
            ) ?? $_dash
        }
        State = {
            $_desc = $_.State
            $_checked = $_desc -eq 'in-use'
            New-Checkbox -PlainText:$_plain_text -Description $_desc $_checked
        }
        Throughput = {
            New-NumberInfo $_.Throughput
        }
        TrimOnAttach = {
            $_checked = $_.TrimOnAttach -eq 'enabled'
            New-Checkbox -PlainText:$_plain_text $_checked
        }
        TrimState = {
            ($_.Attachments | Sort-Object InstanceId, EbsCardIndex, Device | ForEach-Object {
                $_desc = $_.TrimState
                New-Checkbox -PlainText:$_plain_text -Description $_desc ($_desc -eq 'enabled')
            }) ?? $_dash
        }
        VolumeId = {
            $_.VolumeId
        }
        VolumeType = {
            $_.VolumeType
        }
    }

    # Each view defines an array of property names.
    $_view_definition = @{
        Attachments = (
            'VolumeId', 'Name', 'State', 'SnapshotId',
            'Instance', 'Device', 'DeleteOnTermination', 'TrimState', 'AttachTime'
        )
        Attributes = @(
            'VolumeId', 'Name', 'State', 'SnapshotId', 'Instance', 'Device', 'Encrypted',
            'MultiAttach', 'MultiAz', 'TrimOnAttach', 'AvailabilityZone', 'VolumeType', 'Iops', 'Throughput',
            'Size', 'CreateTime'
        )
        Encryption = (
            'VolumeId', 'Name', 'State', 'Encrypted', 'KmsKeyId', 'KmsKeyAlias'
        )
        MultiAz = (
            'VolumeId', 'Name', 'State', 'MultiAz', 'PrimaryAz', 'StandbyAz'
        )
        Default = @(
            'VolumeId', 'Name', 'State', 'SnapshotId', 'Attachments', 'KmsKey', 'AvailabilityZones',
            'VolumeType', 'Iops', 'Throughput', 'Size', 'CreateTime'
        )
    }
    if ($_custom_view = ($_custom_view ?? [string[]]@()))
    {
        $_view = 'Custom'
        $_view_definition['Custom'] = $_custom_view
    }

    try {
        # Get all EBS
        Write-Message -Progress $_cmdlet_name 'Retrieving EBS information.'
        $_ebs_list = Get-EC2Volume -Verbose:$false -Filter $_filter

        # If thre are no EBS volumes, exit early.
        if (-not $_ebs_list) { return }

        # Get all EC2
        Write-Message -Progress $_cmdlet_name 'Retrieving EC2 information.'
        $_ec2_lookup = `
            Get-EC2Instance -Verbose:$false |
            Select-Object -ExpandProperty Instances |
            Group-Object -AsHashTable InstanceId

        # Get all KMS Keys
        Write-Message -Progress $_cmdlet_name 'Retrieving KMS information.'
        $_alias_list = Get-KMSAliasList -Verbose:$false | Where-Object TargetKeyId
        $_alias_lookup = @{}
        foreach ($_alias in $_alias_list){
            if (-not $_alias_lookup.ContainsKey(($_alias.TargetKeyId))) {
                $_alias_lookup[$_alias.TargetKeyId] = @()
            }
            $_alias_lookup[$_alias.TargetKeyId] += $_alias.AliasName
        }
    }
    catch {
        # Remove caught exception emitted into $Error list.
        Pop-ErrorRecord $_

        # Re-throw caught exception.
        $PSCmdlet.ThrowTerminatingError($_)
    }

    # Manufacture the select list, sort list and project list.
    $_select_list, $_sort_list, $_project_list = Get-QueryDefinition `
        -SelectDefinition $_select_definition `
        -ViewDefinition   $_view_definition `
        -View             $_view `
        -GroupBy          $_group_by `
        -Sort             $_sort `
        -Exclude          $_exclude

    # Generate output after sorting and exclusion.
    $_output = $_ebs_list `
        | Select-Object $_select_list | Sort-Object $_sort_list | Select-Object $_project_list | Where-Object $_where

    # If -PassThru, put the objects in the pipeline.
    if ($_pass_thru) {$_output; return }

    # If EnableHtmlOutput is set, output html markup.
    if ($global:EnableHtmlOutput) {
        $_output | Format-Html -GroupBy $_group_by | Remove-PSStyle
        return
    }

    # Print out the output to the terminal.
    $_align_left  = @(
        'Encrypted', 'MultiAttach', 'MultiAz', 'State', 'Trim', 'TrimOnAttach'
    )
    $_align_right = @()
    $_output | Format-Column `
        -AlignLeft $_align_left `
        -AlignRight $_align_right `
        -GroupBy $_group_by `
        -PlainText:$_plain_text `
        -NoRowSeparator:$_no_row_separator
}