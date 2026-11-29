<#
.SYNOPSIS
This cmdlet removes all rules in one or more Security Group(s).
You can specify the Security Group(s) using either the -TagName, -GroupName, or -TagName Parameter.
If none of these three parameters are specified,
this cmdlet attempts to clear the security group saved in the shell variable "DefaultSecurityGroup"

.PARAMETER GroupId
The -GroupId Parameter specifies the Security Group ID.
You can also pass in an array of Security Group IDs.
This parameter supports pipeline inputs.
See example 1.

.PARAMETER GroupName
The -GroupName Parameter specifies the Security Group Name.
You can use glob wildcards to match multiple Security Groups.
You can also pass in an array of Names.
A good use case of this is to remove all rules in default Security Groups at one go.
See example 2.

.PARAMETER TagName
The -TagName Parameter specifies the Security Group's Tag Name.
You can use glob wildcards to match multiple Security Groups.
You can also pass in an array of Names.
See example 3.

.PARAMETER Scope
You can use the -Scope parameter to specify whether you want to clear Inbound, Outbound or All rules.
The default value is "All".

.EXAMPLE
Clear-SecurityGroup -GroupId sg-1234567890abcdef0

This example removes all rules in the Security Group sg-1234567890abcdef0.

.EXAMPLE
Clear-SecurityGroup -GroupName default

This example removes all Security Groups with Group Name that is "default".

.EXAMPLE
Clear-SecurityGroup -TagName example-*

This example removes all Security Groups with Tag Name that starts with "example-".

#>
function Clear-SecurityGroup
{
    [Alias('sg_clear')]
    [CmdletBinding(DefaultParameterSetName = 'TagName', SupportsShouldProcess, ConfirmImpact = 'High')]
    param (
        [Parameter(ParameterSetName = 'GroupId', ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidatePattern('^sg-[0-9a-f]{17}$', ErrorMessage = 'Invalid GroupId.')]
        [string[]]
        $GroupId,

        [Parameter(ParameterSetName = 'TagName', Position = 0)]
        [string[]]
        $TagName,

        [Parameter(ParameterSetName = 'GroupName', Position = 0)]
        [string[]]
        $GroupName,

        [ValidateSet('All', 'Inbound', 'Outbound')]
        [string]
        $Scope = 'All'
    )

    BEGIN
    {
        # For easy pick up.
        $_param_set = $PSCmdlet.ParameterSetName
    }

    PROCESS
    {
        # Use snake_case.
        $_sg_id    = $GroupId
        $_tag_name = $TagName
        $_sg_name  = $GroupName
        $_scope    = $Scope

        # Configure the filter to query the Security Group.
        if (
            -not $PSBoundParameters.ContainsKey('GroupId') -and
            -not $PSBoundParameters.ContainsKey('GroupName') -and
            -not $PSBoundParameters.ContainsKey('TagName')
        ) {
            $_default_sg = Get-DefaultSecurityGroup -Raw

            if (-not $_default_sg)
            {
                Write-Error (
                    'Default Security Group has not been set. ' +
                    'You can only use this cmdlet with no parameters when ' +
                    'Default Security Group have be set using the ''Set-DefaultSecurityGroup'' cmdlet.'
                )
                return
            }
            # Use the default group ID saved in shell variable as the filter value
            $_filter_name  = 'group-id'
            $_filter_value = $_default_sg.GroupId
        } else {
            switch ($_param_set)
            {
                'GroupId' {
                    $_filter_name  = 'group-id'
                    $_filter_value = $_sg_id
                }
                'GroupName' {
                    $_filter_name  = 'group-name'
                    $_filter_value = $_sg_name
                }
                'TagName' {
                    $_filter_name  = 'tag:Name'
                    $_filter_value = $_tag_name
                }
            }
        }

        # Grab the list of Security Groups first.
        try {
            $_sg_list = Get-EC2SecurityGroup -Verbose:$false -Filter @{
                Name   = $_filter_name
                Values = $_filter_value
            }
        }
        catch {
            # Remove caught exception emitted into $Error list.
            Pop-ErrorRecord $_

            # Reposg error as non-terminating.
            $PSCmdlet.WriteError($_)

            # Exit early.
            return
        }

        # If no Security Groups matched the filter value, exit early.
        if (-not $_sg_list)
        {
            Write-Error "No Security Groups were found for '$_filter_value'."
            return
        }

        $_sg_list | ForEach-Object {

            # Generate a friendly display string for the Security Group.
            $_format_sg = $_ | Get-ResourceString `
                -IdPropertyName 'GroupId' -TagPropertyName 'Tags' -StringFormat IdAndName -PlainText

            if ($PSCmdlet.ShouldProcess($_format_sg, "Clear Security Group"))
            {
                $_all_rules      = $null
                $_inbound_rules  = $null
                $_outbound_rules = $null

                $_all_rules = Get-EC2SecurityGroupRule -Verbose:$false -Filter @{Name = 'group-id'; Values = $_.GroupId}

                $_inbound_rules  = $_all_rules | Where-Object -Not IsEgress
                $_outbound_rules = $_all_rules | Where-Object IsEgress

                try {
                    if ($_scope -in @('Inbound', 'All') -and $_inbound_rules) {
                        $_inbound_rules | Revoke-EC2SecurityGroupIngress -Verbose:$false $_.GroupId | Out-Null
                    }

                    if ($_scope -in @('Outbound', 'All') -and $_outbound_rules) {
                        $_outbound_rules | Revoke-EC2SecurityGroupEgress -Verbose:$false $_.GroupId | Out-Null
                    }
                }
                catch {
                    # Remove caught exception emitted into $Error list.
                    Pop-ErrorRecord $_

                    # Report error as non-terminating.
                    $PSCmdlet.WriteError($_)
                }
            }
        }
    }
}