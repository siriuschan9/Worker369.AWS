function Show-Elb
{
    [CmdletBinding()]
    [Alias('elb_show')]
    param (
        [Parameter(Position = 0)]
        [ValidateSet('Logging', 'Network', 'Security')]
        [string]
        $View = 'Network',

        [ValidateSet('Vpc', 'Type', 'Scheme')]
        [string]
        $GroupBy = 'Vpc',

        [Int[]]
        $Sort,

        [Int[]]
        $Exclude,

        [ScriptBlock]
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
    $_group_by         = $GroupBy
    $_sort             = $Sort
    $_exclude          = $Exclude
    $_where            = $Where
    $_pass_thru        = $PassThru.IsPresent
    $_plain_text       = $PlainText.IsPresent
    $_no_row_separator = $NoRowSeparator.IsPresent

    # For easy pick-up.
    $_cmdlet_name = $PSCmdlet.MyInvocation.MyCommand.Name
    $_dash        = $_plain_text ? '-' : "$($PSStyle.Dim)-$($PSStyle.Reset)"
    $_dash_vended = $_plain_text ? 'VENDED: -' : "$($PSStyle.Dim)VENDED: -$($PSStyle.Reset)"
    $_dash_s3     = $_plain_text ? 'LEGACY: -' : "$($PSStyle.Dim)LEGACY: -$($PSStyle.Reset)"

    # Each view defines an array of property names.
    $_view_definition = @{
        'Network' = @(
            'ElbName', 'Type', 'DnsName', 'AvailabilityZone', 'NetworkInterface', 'PrivateIp', 'PublicIp',
            'Ipv6Address'
        )
        'Security' = @(
            'ElbName', 'Type', 'Scheme', 'Listener', 'SecurityGroup', 'WAF', 'DeletionProtection'
        )
        'Logging' = @(
            'ElbName', 'AccessLogs', 'ConnectionLogs', 'HealthCheckLogs'
        )
    }

    # Hashtable for Select-Object.
    $_select_definition = @{
        AccessLogs = {
            $_attributes  = $_attribute_lookup[$_.LoadBalancerArn] | Where-Object Key -like 'access_logs.s3.*'
            $_enabled     = ($_attributes | Where-Object Key -eq 'access_logs.s3.enabled').Value
            $_bucket      = ($_attributes | Where-Object Key -eq 'access_logs.s3.bucket').Value
            $_prefix      = ($_attributes | Where-Object Key -eq 'access_logs.s3.prefix').Value

            $_prefix  = $_prefix -eq '' ? '/' : $_prefix
            $_checked = $_enabled -eq 'true'
            $_desc    = $_checked ? "LEGACY: s3://$($_bucket)$($_prefix)" : $_dash_s3
            New-Checkbox -PlainText:$_plain_text -Description $_desc $_checked

            $_type   = $_.Type -eq 'application' ? 'ALB_ACCESS_LOGS' : 'NLB_ACCESS_LOGS'
            $_vended = $_vended_lookup["$($_.LoadBalancerArn),$($_type)"]
            if ($_vended) {
                $_dst_type = $_vended.DeliveryDestinationType
                $_dst_name = ($_vended.DestinationResourceArn -split ':')[-1]
                $_vended_desc = "VENDED: $($_dst_type):$($_dst_name)"
                New-Checkbox -PlainText:$_plain_text -Description $_vended_desc $true
            } else {
                New-Checkbox -PlainText:$_plain_text -Description $_dash_vended $false
            }
        }
        AvailabilityZone = {
            $_eni_lookup[$_.EniDescription] |
            Sort-Object AvailabilityZone, NetworkInterfaceId |
            Select-Object -ExpandProperty AvailabilityZone
        }
        ConnectionLogs = {
            $_attributes  = $_attribute_lookup[$_.LoadBalancerArn] | Where-Object Key -like 'connection_logs.s3.*'
            $_enabled     = ($_attributes | Where-Object Key -eq 'connection_logs.s3.enabled').Value
            $_bucket      = ($_attributes | Where-Object Key -eq 'connection_logs.s3.bucket').Value
            $_prefix      = ($_attributes | Where-Object Key -eq 'connection_logs.s3.prefix').Value

            $_prefix  = $_prefix -eq '' ? '/' : $_prefix
            $_checked = $_enabled -eq 'true'
            $_desc    = $_checked ? "LEGACY: s3://$($_bucket)$($_prefix)" : $_dash_s3
            New-Checkbox -PlainText:$_plain_text -Description $_desc $_checked

            $_type   = $_.Type -eq 'application' ? 'ALB_CONNECTION_LOGS' : 'NLB_CONNECTION_LOGS'
            $_vended = $_vended_lookup["$($_.LoadBalancerArn),$($_type)"]
            if ($_vended) {
                $_dst_type = $_vended.DeliveryDestinationType
                $_dst_name = ($_vended.DestinationResourceArn -split ':')[-1]
                $_vended_desc = "VENDED: $($_dst_type):$($_dst_name)"
                New-Checkbox -PlainText:$_plain_text -Description $_vended_desc $true
            } else {
                New-Checkbox -PlainText:$_plain_text -Description $_dash_vended $false
            }
        }
        DeletionProtection = {
            $_value = $_attribute_lookup[$_.LoadBalancerArn] |
            Where-Object Key -eq 'deletion_protection.enabled' |
            Select-Object -ExpandProperty Value

            $_checked     = $_value -eq 'true'
            $_description = $_checked ? 'Enabled': 'Disabled'
            New-Checkbox -PlainText:$_plain_text -Description $_description $_checked
        }
        DnsName = {
            $_.DnsName
        }
        ElbName = {
            $_.LoadBalancerName
        }
        HealthCheckLogs = {
            $_attributes  = $_attribute_lookup[$_.LoadBalancerArn] | Where-Object Key -like 'health_check_logs.s3.*'
            $_enabled     = ($_attributes | Where-Object Key -eq 'health_logs.s3.enabled').Value -as [bool]
            $_bucket      = ($_attributes | Where-Object Key -eq 'health_logs.s3.bucket').Value
            $_prefix      = ($_attributes | Where-Object Key -eq 'health_logs.s3.prefix').Value

            $_prefix  = $_prefix -eq '' ? '/' : $_prefix
            $_checked = $_enabled -eq 'true'
            $_desc    = $_checked ? "s3://$($_bucket)$($_prefix)" : $_dash_s3
            New-Checkbox -PlainText:$_plain_text -Description $_desc $_checked

            $_type   = $_.Type -eq 'application' ? 'ALB_HEALTH_CHECK_LOGS' : 'NLB_HEALTH_CHECK_LOGS'
            $_vended = $_vended_lookup["$($_.LoadBalancerArn),$($_type)"]
            if ($_vended) {
                $_dst_type = $_vended.DeliveryDestinationType
                $_dst_name = ($_vended.DestinationResourceArn -split ':')[-1]
                $_vended_desc = "VENDED: $($_dst_type):$($_dst_name)"
                New-Checkbox -PlainText:$_plain_text -Description $_vended_desc $true
            } else {
                New-Checkbox -PlainText:$_plain_text -Description $_dash_vended $false
            }
        }
        Ipv6Address = {
            $_eni_lookup[$_.EniDescription] |
            Sort-Object AvailabilityZone, NetworkInterfaceId |
            ForEach-Object {
                $_.Ipv6Addresses `
                    ? ($_.Ipv6Addresses.Ipv6Address | New-IPv6Address) `
                    : $_dash
            }
        }
        Listener = {
            if ($_.Type -eq 'gateway') {
                return $_dash
            }
            $_results = $_listener_lookup[$_.LoadBalancerArn] | ForEach-Object {
                $_has_tls = $null -ne $_.SslPolicy
                $_has_tls ? "$($_.Protocol):$($_.Port) - $($_.SslPolicy)" : "$($_.Protocol):$($_.Port)"
            }
            $_results ?? $_dash
        }
        NetworkInterface = {
            $_eni_lookup[$_.EniDescription] |
            Sort-Object AvailabilityZone, NetworkInterfaceId |
            ForEach-Object {
                $_ | Get-ResourceString -IdPropertyName NetworkInterfaceId -TagPropertyName Tags -PlainText:$_plain_text
            }
        }
        PrivateIp = {
            $_eni_lookup[$_.EniDescription] |
            Sort-Object ssAvailabilityZone, NetworkInterfaceId |
            ForEach-Object {
                $_.PrivateIpAddresses `
                    ? ($_.PrivateIpAddresses.PrivateIpAddress | New-IPv4Address) `
                    : $_dash
            }
        }
        PublicIp = {
            $_eni_lookup[$_.EniDescription] |
            Sort-Object AvailabilityZone, NetworkInterfaceId |
            ForEach-Object {
                $_.Association `
                    ? ($_.Association.PublicIp | New-IPv4Address) `
                    : $_dash
            }
        }
        Scheme = {
            $_.Scheme ?? $_dash
        }
        SecurityGroup = {
            $_results = $_.SecurityGroups | Where-Object { $null -ne $_ } | ForEach-Object {
                $_sg_lookup[$_] |
                Get-ResourceString -IdPropertyName 'GroupId' -NamePropertyName 'GroupName' -PlainText:$_plain_text
            }
            $_results ?? $_dash
        }
        Type = {
            $_.Type
        }
        Vpc = {
            $_vpc_lookup[$_.VpcId] |
            Get-ResourceString -IdPropertyName VpcId -TagPropertyName Tags -PlainText:$_plain_text
        }
        WAF = {
            $_waf = $_waf_lookup[$_.LoadBalancerArn] | Select-Object -ExpandProperty Name
            $_waf = $_waf ?? 'No WAF Attached'
            New-Checkbox -PlainText:$_plain_text -Description $_waf ($_waf -ne 'No WAF Attached')
        }
    }

    try {
        # Fetch ELB information.
        Write-Message -Progress $_cmdlet_name 'Fetching ELB information.'
        $_elb_list = Get-ELB2LoadBalancer -Verbose:$false | ForEach-Object {
            $_part1 = $_.Type -eq 'application' ? 'ELB app' : $_.Type -eq 'network' ? 'ELB net' : 'ELB gwy'
            $_part2 = $_.LoadBalancerName
            $_part3 = $_.LoadBalancerArn -split '/' | Select-Object -Last 1
            $_ | Add-Member EniDescription "$($_part1)/$($_part2)/$($_part3)"
            $_
        }

        # Exit early if there are no target groups.
        if (-not $_elb_list) { return }

        # Fetch VPC information.
        Write-Message -Progress $_cmdlet_name 'Fetching ELB information.'
        $_vpc_lookup = `
            Get-EC2Vpc -Verbose:$false -Filter @{ Name = 'vpc-id'; Values = $_elb_list.VpcId } |
            Group-Object -AsHashTable VpcId

        # Fetch ENI information.
        Write-Message -Progress $_cmdlet_name 'Fetching ENI information.'
        $_eni_lookup = Get-EC2NetworkInterface -Verbose:$false -Filter @{
            Name   = 'description'
            Values = $_elb_list.EniDescription
        } | Group-Object -AsHashTable Description

        # Fetch ELB attributes.
        if ($_view -in @('Security', 'Logging'))
        {
            # Fetch ELB attributes.
            Write-Message -Progress $_cmdlet_name 'Fetching ELB attributes.'
            $_attribute_lookup = @{}
            $_elb_list | ForEach-Object {
                $_attribute_lookup[$_.LoadBalancerArn] = `
                    Get-ELB2LoadBalancerAttribute -Verbose:$false $_.LoadBalancerArn
            }

            # Fetch Vended Logs.
            Write-Message -Progress $_cmdlet_name 'Fetching vended logs.'
            $_delivery_src_list = @(Find-CWLDeliverySource -Verbose:$false)
            $_delivery_list     = @(Find-CWLDelivery -Verbose:$false)
            $_delivery_dst_list = @(Find-CWLDeliveryDestination -Verbose:$false)

            $_vended_lookup = @{}
            $_vended_list = $_delivery_src_list `
                | InnerJoin-Object $_delivery_list `
                    -Using {($Left.Arn -split ':')[-1] -eq $Right.DeliverySourceName} `
                | Select-Object `
                    @{N = 'DeliverySourceArns'; E = {$_.ResourceArns}},
                    LogType,
                    DeliverySourceName,
                    DeliveryDestinationArn `
                | InnerJoin-Object $_delivery_dst_list `
                    -Using {($Left.DeliveryDestinationArn -split ':')[-1] -eq $Right.Name} `
                | Select-Object `
                    DeliverySourceArns,
                    DeliverySourceName,
                    LogType,
                    DeliveryDestinationArn,
                    DeliveryDestinationType,
                    @{N = 'DestinationResourceArn'; E= {$_.DeliveryDestinationConfiguration.DestinationResourceArn}}

            foreach ($_vended in $_vended_list) {
                foreach ($_src in $_vended.DeliverySourceArns) {
                    if (-not $_vended_lookup["$($_src),$($_vended.LogType)"]) {
                        $_vended_lookup["$($_src),$($_vended.LogType)"] = @()
                    }
                    $_vended_lookup["$($_src),$($_vended.LogType)"] += [PSCustomObject]@{
                        DestinationResourceArn  = $_vended.DestinationResourceArn
                        DeliveryDestinationType = $_vended.DeliveryDestinationType
                    }
                }
            }
        }

        if ($_view -in @('Security'))
        {
            # Fetch ELB Listeners.
            Write-Message -Progress $_cmdlet_name 'Fetching ELB listeners.'
            $_listener_lookup = @{}
            $_elb_list | ForEach-Object {
                $_listener_lookup[$_.LoadBalancerArn] = `
                    Get-ELB2Listener -Verbose:$false -LoadBalancerArn $_.LoadBalancerArn
            }
            # Fetch WAF.
            Write-Message -Progress $_cmdlet_name 'Fetching WAF attachments.'
            $_waf_lookup = @{}
            $_elb_list | Where-Object Type -eq 'application' | ForEach-Object {
                $_elb = $_
                $_waf_lookup[$_.LoadBalancerArn] = Invoke-AwsApi {
                    Get-WAF2WebACLForResource -Verbose:$false $_elb.LoadBalancerArn
                }
            }
            # Fetch security groups.
            Write-Message -Progress $_cmdlet_name 'Fetching security groups.'
            $_sg_lookup = Get-EC2SecurityGroup -Verbose:$false -Filter @{
                Name   = 'group-id'
                Values = $_elb_list.SecurityGroups
            } | Group-Object -AsHashTable GroupId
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
    $_output = $_elb_list `
        | Select-Object $_select_list `
        | Sort-Object   $_sort_list `
        | Select-Object $_project_list `
        | Where-Object  $_where

    # If -PassThru, put the objects in the pipeline.
    if ($_pass_thru) {$_output; return }

    # If EnableHtmlOutput is set, output html markup.
    if ($global:EnableHtmlOutput) {
        $_output | Format-Html -GroupBy $_group_by | Remove-PSStyle
        return
    }
    # Print out the output to the terminal.
    $_align_left  = @('WAF', 'DeletionProtection', 'AccessLogs', 'ConnectionLogs', 'HealthCheckLogs')
    $_align_right = @()
    $_output | Format-Column `
        -AlignLeft $_align_left `
        -AlignRight $_align_right `
        -GroupBy $_group_by `
        -PlainText:$_plain_text `
        -NoRowSeparator:$_no_row_separator
}
